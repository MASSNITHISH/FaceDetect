import cv2
import time
import datetime
import numpy as np
import threading
import sys
import os
os.environ["OPENCV_FFMPEG_CAPTURE_OPTIONS"] = "rtsp_transport;tcp|fflags;nobuffer|analyzeduration;0"
import subprocess
from urllib.parse import urlparse, urlunparse, quote
from flask import Flask, Response, jsonify, request, send_from_directory
from flask_cors import CORS

import json

CAMERA_STATE_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "cameras_state.json")

def save_cameras_state(cameras):
    """Persist camera list to disk so additions survive restarts."""
    try:
        with open(CAMERA_STATE_FILE, 'w') as f:
            json.dump(cameras, f, indent=2)
    except Exception as e:
        print(f"Error saving cameras state: {e}")

def load_cameras_state():
    """Load persisted cameras, fall back to Config.CAMERA_SOURCES if none saved."""
    try:
        if os.path.exists(CAMERA_STATE_FILE):
            with open(CAMERA_STATE_FILE, 'r') as f:
                data = json.load(f)
                if data:  # non-empty
                    return data
    except Exception as e:
        print(f"Error loading cameras state: {e}")
    return None

sys.path.append(os.path.dirname(os.path.abspath(__file__)))

STATE_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "system_state.json")

def save_system_state(started):
    try:
        with open(STATE_FILE, 'w') as f:
            json.dump({"system_started": started}, f)
    except Exception as e:
        print(f"Error saving state: {e}")

def load_system_state():
    try:
        if os.path.exists(STATE_FILE):
            with open(STATE_FILE, 'r') as f:
                data = json.load(f)
                return data.get("system_started", False)
    except Exception as e:
        print(f"Error loading state: {e}")
    return False

from config import Config
from database_manager import DatabaseManager
from face_recognizer import FaceRecognizer
from attendance_manager import AttendanceManager

web_build_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', 'face_rec_web', 'build', 'web'))
app = Flask(__name__, static_folder=web_build_dir, static_url_path="")
CORS(app, resources={r"/*": {"origins": "*"}})

current_frames = {} # Keyed by cam_id
current_jpeg_frames = {} # Keyed by cam_id
frame_condition = threading.Condition()
frame_lock = threading.Lock()
running = True
monitored_camera_ids = set()
monitored_lock = threading.Lock()

stats_data = {
    "total_employees": 0,
    "today_entries": 0,
    "status": "Waiting for Login",
    "camera": "Multiple",
    "available_cameras": []
}

def update_today_entries_stat():
    """Query DB for today's unique entry count and update stats_data."""
    global stats_data
    try:
        db = DatabaseManager()
        db.connect()
        today_str = datetime.date.today().strftime('%Y-%m-%d')
        db.cursor.execute(
            "SELECT COUNT(*) FROM attendance_logs WHERE entry_time >= ?",
            (today_str + ' 00:00:00',)
        )
        row = db.cursor.fetchone()
        stats_data["today_entries"] = row[0] if row else 0
        db.close()
    except Exception as e:
        print(f"Error updating today_entries: {e}")

system_started = load_system_state()
system_start_lock = threading.Lock()

# Load cameras from persistent state, or fall back to config
_saved_cameras = load_cameras_state()
if _saved_cameras is not None:
    Config.CAMERA_SOURCES = _saved_cameras
    print(f"Loaded {len(Config.CAMERA_SOURCES)} camera(s) from saved state.")

def get_current_cameras():
    return getattr(Config, 'CAMERA_SOURCES', [{"id": "cam_0", "name": "Webcam", "source": 0}])

def start_monitoring_system():
    global system_started, stats_data
    with system_start_lock:
        print("Ensuring Monitoring System is active...")
        stats_data["status"] = "Online"
        
        if system_started:
            save_system_state(True)
            return  # Prevent multiple thread starts
            
        # Start camera threads
        for cam_info in get_current_cameras():
            t = threading.Thread(target=camera_worker, args=(cam_info,), daemon=True)
            t.start()
            
        system_started = True
        save_system_state(True)

def stop_monitoring_system():
    global system_started, stats_data
    with system_start_lock:
        if not system_started:
            save_system_state(False)
            return
        print("Stopping Monitoring Cameras...")
        stats_data["status"] = "Waiting for Login"
        system_started = False
        save_system_state(False)

# Keyed by cam_id, stores the last detected embedding from that camera
camera_embeddings = {} 
embedding_lock = threading.Lock()

global_att_manager = None
att_lock = threading.Lock()
known_data_global = {}
match_dict_global = {} # Pre-built dict for matching {code: embedding}
data_lock = threading.Lock()

global_fr_system = None
fr_init_lock = threading.Lock()
fr_inference_lock = threading.Lock()

def get_fr_system():
    global global_fr_system
    if global_fr_system is None:
        with fr_init_lock:
            if global_fr_system is None:
                global_fr_system = FaceRecognizer(threshold=Config.SIMILARITY_THRESHOLD)
    return global_fr_system

def get_available_cameras(max_tested=5):
    available = []
    for i in range(max_tested):
        cap = cv2.VideoCapture(i)
        if cap.isOpened():
            available.append(i)
            cap.release()
    return available

def load_known_faces(db_manager):
    employees = db_manager.get_all_employees()
    known_faces = {}
    print(f"Loading {len(employees)} employees from database...")
    for emp in employees:
        code = emp[0]
        name = emp[1]
        embedding_str = emp[2]
        try:
            if embedding_str is None or str(embedding_str).strip() == '':
                continue
            embedding = np.array([float(x) for x in embedding_str.split(',')])
            known_faces[code] = {'embedding': embedding, 'name': name}
        except Exception as e:
            print(f"Error loading embedding for {code}: {e}")
    return known_faces

def refresh_global_data():
    global known_data_global, match_dict_global, stats_data
    db_manager = DatabaseManager()
    try:
        db_manager.connect()
        new_data = load_known_faces(db_manager)
        new_match_dict = {code: data['embedding'] for code, data in new_data.items()}
        with data_lock:
            known_data_global = new_data
            match_dict_global = new_match_dict
        stats_data["total_employees"] = len(new_data)
        db_manager.close()
        print(f"Global data refreshed: {len(new_data)} employees.")
    except Exception as e:
        print(f"Error refreshing global data: {e}")

@app.route('/video_feed')
def video_feed():
    cam_id = request.args.get('camera_id')
    if not cam_id and getattr(Config, 'CAMERA_SOURCES', None):
        cam_id = Config.CAMERA_SOURCES[0]['id']
        
    def generate():
        last_frame_data = None
        while running:
            # Wait for a new frame signal
            with frame_condition:
                frame_condition.wait(timeout=1.0)
            
            frame_bytes = None
            with frame_lock:
                if cam_id in current_jpeg_frames:
                    frame_bytes = current_jpeg_frames[cam_id]
            
            # Avoid sending the exact same frame twice to save bandwidth and reduce lag
            if frame_bytes is None or frame_bytes == last_frame_data:
                continue
                
            last_frame_data = frame_bytes
            yield (b'--frame\r\n'
                   b'Content-Type: image/jpeg\r\n\r\n' + frame_bytes + b'\r\n')
    return Response(generate(), mimetype='multipart/x-mixed-replace; boundary=frame')

@app.route('/login', methods=['POST'])
def login():
    data = request.json
    username = data.get('username')
    email = data.get('email')
    password = data.get('password')
    
    db = DatabaseManager()
    db.connect()
    user = db.authenticate_user(username, email, password)
    db.close()

    if user:
        # user[0] is username, user[1] is role
        start_monitoring_system()
        return jsonify({
            "status": "success", 
            "message": "Login successful",
            "username": user[0],
            "role": user[1]
        })
    
    return jsonify({"status": "error", "message": "Invalid credentials provided"}), 401

@app.route('/logout', methods=['POST'])
def logout():
    stop_monitoring_system()
    return jsonify({"status": "success", "message": "Logged out and monitoring stopped"})

@app.route('/stats')
def get_stats():
    return jsonify(stats_data)

@app.route('/employees')
def get_employees():
    db_manager = DatabaseManager()
    db_manager.connect()
    employees_raw = db_manager.get_all_employees()
    db_manager.close()
    return jsonify([
        {"employee_code": emp[0], "name": emp[1], "has_embedding": bool(emp[2])}
        for emp in employees_raw
    ])

@app.route('/attendance')
def get_attendance():
    search_query = request.args.get('search', '')
    date_from = request.args.get('date_from', '')
    date_to = request.args.get('date_to', '')
    time_from = request.args.get('time_from', '') # e.g. "08:00"
    time_to = request.args.get('time_to', '')     # e.g. "17:00"

    db_manager = DatabaseManager()
    db_manager.connect()
    
    sql = """
        SELECT l.id, l.employee_code, e.name, l.camera_name, l.entry_time, l.exit_time,
               l.total_duration_seconds, l.capture_path, l.video_path
        FROM attendance_logs l
        LEFT JOIN employee_faces e ON l.employee_code = e.employee_code
        WHERE 1=1
    """
    params = []
    if search_query:
        sql += " AND (l.employee_code LIKE ? OR e.name LIKE ?)"
        params += [f"%{search_query}%", f"%{search_query}%"]
    
    if date_from:
        sql += " AND l.entry_time >= ?"
        params.append(date_from + ' 00:00:00')
    if date_to:
        sql += " AND l.entry_time <= ?"
        params.append(date_to + ' 23:59:59')

    # Access SQL doesn't have native TIME type like MySQL, 
    # but we can filter by comparing formatted time strings or using Hour(entry_time) etc.
    # Format(entry_time, 'hh:nn') is valid in Access
    if time_from:
        sql += " AND Format(l.entry_time, 'hh:nn') >= ?"
        params.append(time_from)
    if time_to:
        sql += " AND Format(l.entry_time, 'hh:nn') <= ?"
        params.append(time_to)

    sql += " ORDER BY l.entry_time DESC"
    
    try:
        if params:
            db_manager.cursor.execute(sql, params)
        else:
            db_manager.cursor.execute(sql)
        rows = db_manager.cursor.fetchall()
    except Exception as e:
        db_manager.close()
        return jsonify({"error": str(e)}), 500
    
    db_manager.close()
    results = []
    for row in rows:
        capture_path = row[7]
        video_path = row[8] if len(row) > 8 else None
        results.append({
            "id": row[0], "employee_code": row[1], "name": row[2], "camera_name": row[3],
            "entry_time": row[4].isoformat() if row[4] else None,
            "exit_time": row[5].isoformat() if row[5] else None,
            "duration": row[6],
            "capture_path": f"/captures/{os.path.basename(capture_path)}" if capture_path and os.path.exists(capture_path) else None,
            "video_path": f"/video_file/{os.path.basename(video_path)}" if video_path and os.path.exists(video_path) else None
        })
    return jsonify(results)

@app.route('/captures/<filename>')
def get_capture(filename):
    captures_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "captures")
    return send_from_directory(captures_dir, filename)

@app.route('/video_file/<filename>')
def get_video_file(filename):
    video_dir = Config.VIDEO_STORAGE_DIR
    if not os.path.exists(video_dir):
        os.makedirs(video_dir)
    return send_from_directory(video_dir, filename)

@app.route('/archive/videos')
def list_archived_videos():
    video_dir = Config.VIDEO_STORAGE_DIR
    if not os.path.exists(video_dir):
        os.makedirs(video_dir)
    videos = []
    for f in sorted(os.listdir(video_dir), reverse=True):
        if f.lower().endswith(('.mp4', '.avi', '.mkv', '.mov')):
            fpath = os.path.join(video_dir, f)
            stats = os.stat(fpath)
            videos.append({
                "name": f,
                "url": f"/video_file/{f}",
                "size": stats.st_size,
                "modified": datetime.datetime.fromtimestamp(stats.st_mtime).isoformat()
            })
    return jsonify(videos)

@app.route('/cameras')
def get_cameras():
    global stats_data
    available = get_available_cameras()
    stats_data["available_cameras"] = available
    cameras = get_current_cameras()
    return jsonify({
        "configured": [{"id": c.get("id", f"cam_{c.get('source')}"), "name": c.get("name", "Unknown"), "source": str(c.get("source", ""))} for c in cameras],
        "available_indices": available
    })

@app.route('/add_camera', methods=['POST'])
def add_camera():
    data = request.json
    name = data.get('name', '').strip()
    source = data.get('source', '').strip() if isinstance(data.get('source'), str) else data.get('source')
    
    if not name:
        return jsonify({"status": "error", "message": "Camera name is required"}), 400
    if source is None or source == '':
        return jsonify({"status": "error", "message": "Camera source (index or RTSP URL) is required"}), 400
    
    # Convert to int if it's a numeric string (local webcam index)
    if isinstance(source, str) and source.isdigit():
        source = int(source)
    
    if not hasattr(Config, 'CAMERA_SOURCES') or Config.CAMERA_SOURCES is None:
        Config.CAMERA_SOURCES = []
    
    if len(Config.CAMERA_SOURCES) >= 500:
        return jsonify({"status": "error", "message": "Maximum limit of 500 cameras reached."}), 400
    
    # Check for duplicate source
    for existing in Config.CAMERA_SOURCES:
        if str(existing.get('source')) == str(source):
            return jsonify({"status": "error", "message": f"A camera with source '{source}' already exists."}), 409
    
    # Ensure a unique cam_id by checking timestamp
    ts_suffix = int(time.time() * 1000) % 10000
    cam_id = f"cam_{len(Config.CAMERA_SOURCES)}_{ts_suffix}"
    new_cam = {"id": cam_id, "name": name, "source": source}
    Config.CAMERA_SOURCES.append(new_cam)
    
    # Persist updated camera list so it survives restarts
    save_cameras_state(Config.CAMERA_SOURCES)
    
    # Start camera worker thread if monitoring is active
    if system_started:
        t = threading.Thread(target=camera_worker, args=(new_cam,), daemon=True)
        t.start()
    
    return jsonify({"status": "success", "message": f"Camera '{name}' added successfully", "camera_id": cam_id})

@app.route('/delete_camera', methods=['POST'])
def delete_camera_api():
    data = request.json
    cam_id = data.get('cam_id', '').strip()
    if not cam_id:
        return jsonify({"status": "error", "message": "cam_id is required"}), 400
    
    cameras = get_current_cameras()
    new_list = [c for c in cameras if c.get('id') != cam_id]
    if len(new_list) == len(cameras):
        return jsonify({"status": "error", "message": "Camera not found"}), 404
    
    Config.CAMERA_SOURCES = new_list
    save_cameras_state(Config.CAMERA_SOURCES)
    
    with monitored_lock:
        if cam_id in monitored_camera_ids:
            monitored_camera_ids.remove(cam_id)
            
    return jsonify({"status": "success", "message": f"Camera {cam_id} removed and monitoring thread will stop."})

@app.route('/active_sessions')
def get_active_sessions():
    if not global_att_manager:
        return jsonify([])
    sessions = []
    with att_lock:
        for code, data in global_att_manager.active_sessions.items():
            emp_name = known_data_global.get(code, {}).get("name", "Unknown")
            entry_dt = data["entry_time"]
            last_dt = data["last_seen"]
            duration_s = (datetime.datetime.now() - entry_dt).total_seconds()
            sessions.append({
                "employee_code": code,
                "name": emp_name,
                "entry_time": entry_dt.isoformat(),
                "last_seen": last_dt.isoformat(),
                "duration_seconds": int(duration_s),
            })
    return jsonify(sessions)

@app.route('/config', methods=['GET', 'POST'])
def manage_config():
    if request.method == 'GET':
        return jsonify({
            "inactivity_timeout": getattr(Config, 'INACTIVITY_TIMEOUT_SECONDS', 5),
            "entry_cooldown": getattr(Config, 'ENTRY_COOLDOWN_SECONDS', 60),
            "frame_skip_rate": getattr(Config, 'FRAME_SKIP_RATE', 1)
        })
    else:
        data = request.json
        if "inactivity_timeout" in data:
            Config.INACTIVITY_TIMEOUT_SECONDS = data["inactivity_timeout"]
            if global_att_manager:
                with att_lock:
                    global_att_manager.set_inactivity_timeout(data["inactivity_timeout"])
        if "entry_cooldown" in data:
            Config.ENTRY_COOLDOWN_SECONDS = data["entry_cooldown"]
            if global_att_manager:
                with att_lock:
                    global_att_manager.entry_cooldown_seconds = data["entry_cooldown"]
        if "frame_skip_rate" in data:
            Config.FRAME_SKIP_RATE = data["frame_skip_rate"]
        return jsonify({"status": "success", "message": "Configuration updated"})

@app.route('/add_employee_manual', methods=['POST'])
def add_employee_manual():
    data = request.json
    code = data.get('employee_code')
    name = data.get('name')
    if not code or not name:
        return jsonify({"status": "error", "message": "Missing code or name"}), 400
    
    db_manager = DatabaseManager()
    db_manager.connect()
    success = db_manager.add_employee(code, name, "")
    db_manager.close()
    
    if success:
        refresh_global_data()
        return jsonify({"status": "success", "message": f"Employee {name} added"})
    return jsonify({"status": "error", "message": "Failed to add employee or already exists"}), 500

@app.route('/refresh', methods=['POST'])
def trigger_refresh():
    refresh_global_data()
    return jsonify({"status": "success", "message": "Global data refreshed"})

@app.route('/capture_face', methods=['POST'])
def capture_face():
    data = request.json
    code = data.get('employee_code')
    cam_id = data.get('camera_id')
    
    if not code:
        return jsonify({"status": "error", "message": "Missing employee code"}), 400

    if not cam_id and getattr(Config, 'CAMERA_SOURCES', None):
        cam_id = Config.CAMERA_SOURCES[0]['id']

    db_manager = DatabaseManager()
    db_manager.connect()
    
    try:
        with embedding_lock:
            embedding = camera_embeddings.get(cam_id)
            if embedding is None:
                db_manager.close()
                return jsonify({"status": "error", "message": f"No face currently detected in camera {cam_id}."}), 400
            emp_embedding_str = ",".join(map(str, embedding.tolist()))
        
        db_manager.cursor.execute("UPDATE employee_faces SET face_embedding = ? WHERE employee_code = ?", (emp_embedding_str, code))
        db_manager.conn.commit()
        db_manager.close()
        refresh_global_data()
        return jsonify({"status": "success", "message": "Face captured and registered"})
    except Exception as e:
        if db_manager.conn:
             db_manager.close()
        return jsonify({"status": "error", "message": f"Database error: {str(e)}"}), 500

@app.route('/launch_registration', methods=['POST'])
def launch_registration():
    data = request.json
    code = data.get('employee_code')
    name = data.get('name')
    
    if not code or not name:
        return jsonify({"status": "error", "message": "Missing employee code or name"}), 400
    
    try:
        python_exe = sys.executable.replace("python.exe", "pythonw.exe")
        script_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "register_employee.py")
        cmd = f'"{python_exe}" "{script_path}" --code "{code}" --name "{name}"'
        subprocess.Popen(cmd, shell=True)
        return jsonify({"status": "success", "message": "Launch registration window"})
    except Exception as e:
        return jsonify({"status": "error", "message": str(e)}), 500

@app.route('/delete_employee', methods=['DELETE'])
def delete_employee():
    data = request.json
    code = data.get('employee_code')
    if not code:
        return jsonify({"status": "error", "message": "Missing employee code"}), 400
    
    db_manager = DatabaseManager()
    db_manager.connect()
    success = db_manager.delete_employee(code)
    db_manager.close()
    
    if success:
        refresh_global_data()
        return jsonify({"status": "success", "message": f"Employee {code} deleted"})
    return jsonify({"status": "error", "message": "Failed to delete employee"}), 500

@app.route('/export/attendance')
def export_attendance_csv():
    """Export attendance logs as a downloadable CSV file."""
    import csv
    import io
    search_query = request.args.get('search', '')
    date_from   = request.args.get('date_from', '')
    date_to     = request.args.get('date_to', '')
    time_from   = request.args.get('time_from', '')
    time_to     = request.args.get('time_to', '')

    db = DatabaseManager()
    db.connect()
    sql = """
        SELECT l.id, l.employee_code, e.name, l.camera_name, l.entry_time, l.exit_time,
               l.total_duration_seconds
        FROM attendance_logs l
        LEFT JOIN employee_faces e ON l.employee_code = e.employee_code
        WHERE 1=1
    """
    params = []
    if search_query:
        sql += " AND (l.employee_code LIKE ? OR e.name LIKE ?)"
        params += [f"%{search_query}%", f"%{search_query}%"]
    if date_from:
        sql += " AND l.entry_time >= ?"
        params.append(date_from + ' 00:00:00')
    if date_to:
        sql += " AND l.entry_time <= ?"
        params.append(date_to + ' 23:59:59')
    
    if time_from:
        sql += " AND Format(l.entry_time, 'hh:nn') >= ?"
        params.append(time_from)
    if time_to:
        sql += " AND Format(l.entry_time, 'hh:nn') <= ?"
        params.append(time_to)

    sql += " ORDER BY l.entry_time DESC"
    try:
        db.cursor.execute(sql, params) if params else db.cursor.execute(sql)
        rows = db.cursor.fetchall()
    except Exception as e:
        db.close()
        return jsonify({"error": str(e)}), 500
    db.close()

    output = io.StringIO()
    writer = csv.writer(output)
    writer.writerow(['Employee Code', 'Name', 'Camera', 'Entry Time', 'Exit Time', 'Duration (min)'])
    for row in rows:
        # row indexes: 0:id, 1:employee_code, 2:name, 3:camera_name, 4:entry_time, 5:exit_time, 6:duration
        writer.writerow([
            row[1], # Employee Code
            row[2] or 'Unknown', # Name
            row[3] or '-', # Camera
            row[4].strftime('%Y-%m-%d %H:%M:%S') if row[4] else '', # Entry Time
            row[5].strftime('%Y-%m-%d %H:%M:%S') if row[5] else 'Active', # Exit Time
            f"{(row[6] / 60):.1f}" if row[6] else '0.0' # Duration (min)
        ])
    output.seek(0)
    from flask import make_response
    resp = make_response(output.getvalue())
    filename = f"attendance_{datetime.date.today().isoformat()}.csv"
    resp.headers['Content-Type'] = 'text/csv'
    resp.headers['Content-Disposition'] = f'attachment; filename="{filename}"'
    return resp

@app.route('/', defaults={'path': ''})
@app.route('/<path:path>')
def serve_flutter_web(path):
    if path != "" and os.path.exists(os.path.join(web_build_dir, path)):
        return send_from_directory(web_build_dir, path)
    else:
        if os.path.exists(os.path.join(web_build_dir, 'index.html')):
            return send_from_directory(web_build_dir, 'index.html')
        return "Web interface not built. Please run 'flutter build web' in face_rec_web directory.", 404

class FrameCapturer:
    """Dedicated thread to capture frames at max speed to prevent buffer lag."""
    def __init__(self, source):
        self.cap = cv2.VideoCapture(source)
        self.cap.set(cv2.CAP_PROP_BUFFERSIZE, 1)
        self.cap.set(cv2.CAP_PROP_FOURCC, cv2.VideoWriter_fourcc(*'MJPG'))
        self.frame = None
        self.ret = False
        self.running = True
        self.thread = threading.Thread(target=self._update, daemon=True)
        self.thread.start()

    def _update(self):
        while self.running:
            if self.cap.isOpened():
                self.ret, self.frame = self.cap.read()
                if not self.ret:
                    time.sleep(0.01)
            else:
                time.sleep(1.0)
            # Yield slightly to prevent 100% CPU usage if camera is very fast or failing
            time.sleep(0.001)
    
    def read(self):
        return self.ret, self.frame

    def stop(self):
        self.running = False
        if self.cap.isOpened():
            self.cap.release()

def camera_worker(cam_info):
    global running, stats_data
    cam_id = cam_info.get("id", f"cam_{cam_info.get('source')}")
    cam_name = cam_info.get("name", "Unknown Camera")
    cam_source = cam_info.get("source", 0)
    
    fr_system = get_fr_system()
    capturer = FrameCapturer(cam_source)
    print(f"[{cam_id}] Starting high-perf worker: {cam_source}")
    
    cam_state = {
        'last_detect_time': 0,
        'last_detected_faces': [],
        'inference_active': False,
        'last_jpeg_hash': None # Added to track last sent frame
    }
    detection_interval = getattr(Config, 'DETECTION_INTERVAL_SECONDS', 0.2)

    def record_clip_async(log_id, source, camera_label):
        if not getattr(Config, 'VIDEO_RECORDING_ENABLED', False): return
        try:
            duration_s = int(getattr(Config, 'RECORDING_DURATION_SECONDS', 10))
            video_dir = getattr(Config, 'VIDEO_STORAGE_DIR', os.path.join(os.path.dirname(os.path.abspath(__file__)), "recordings"))
            if not os.path.exists(video_dir): os.makedirs(video_dir)
            ts = datetime.datetime.now().strftime('%Y%m%d_%H%M%S')
            safe_label = "".join(ch if ch.isalnum() or ch in ("-", "_") else "_" for ch in str(camera_label))
            filename = f"{safe_label}_{ts}.mp4"
            out_path = os.path.join(video_dir, filename)
            
            r_init, f_init = capturer.read()
            if not r_init or f_init is None: return
            height, width = f_init.shape[:2]
            fps = 10.0 # Force stable FPS for video writing
            
            writer = cv2.VideoWriter(out_path, cv2.VideoWriter_fourcc(*'mp4v'), fps, (width, height))
            end_t = time.time() + duration_s
            last_frame_bytes = None
            
            while time.time() < end_t and running:
                r2, f2 = capturer.read()
                if r2 and f2 is not None:
                    # Very simple duplicate frame check to avoid burning CPU writing the strict same frame
                    # since capturer gets frame as fast as camera provides, which may be slower than our loop
                    writer.write(f2)
                time.sleep(1.0 / fps)
                
            writer.release()
            
            if global_att_manager and log_id:
                with att_lock: global_att_manager.attach_video_to_log(log_id, out_path)
        except Exception as e: print(f"[{cam_id}] Clip Error: {e}")

    with monitored_lock: monitored_camera_ids.add(cam_id)

    while running:
        with monitored_lock:
            if cam_id not in monitored_camera_ids: break

        if not system_started:
            time.sleep(1.0)
            continue
            
        ret, frame = capturer.read()
        if not ret or frame is None:
            time.sleep(0.1)
            continue
            
        # Optimization: Don't process or re-send the same frame again
        frame_id = id(frame)
        if cam_state.get('last_frame_id') == frame_id:
            time.sleep(0.001)
            continue
        cam_state['last_frame_id'] = frame_id
            
        current_time = time.time()
        
        # Heavy detection decoupled by interval and asynchronous thread
        if (current_time - cam_state['last_detect_time']) >= detection_interval and not cam_state['inference_active']:
            cam_state['inference_active'] = True
            
            # Work on a copy/resize to keep it ultra fast
            # We don't need manual resize as the model's prepare() with det_size handles this correctly
            orig_frame = frame.copy()
            
            def run_inference(o_frame):
                try:
                    with fr_inference_lock:
                        faces = fr_system.detect_faces(o_frame)
                    
                    # Update faces immediately so the UI doesn't get "stuck" if the loop crashes later
                    cam_state['last_detected_faces'] = faces
                    
                    for face in faces:
                        if getattr(face, 'embedding', None) is None:
                            continue
                            
                        # Recognition
                        with data_lock: m_dict = match_dict_global
                        match_code, score = fr_system.match_face(face.embedding, m_dict)
                        face.match_code = match_code
                        face.match_score = score
                        
                        if not match_code:
                            # Log the best similarity score found even if not recognized
                            print(f"[{cam_id}] Unrecognized face. Best score: {score:.3f} (Threshold: {fr_system.threshold})")
                        
                        if match_code and global_att_manager:
                            try:
                                lvl = global_att_manager.process_detection(match_code, cam_name, o_frame)
                                if lvl:
                                    update_today_entries_stat()
                                    threading.Thread(target=record_clip_async, args=(lvl, cam_source, cam_name), daemon=True).start()
                            except Exception as inner_e:
                                print(f"[{cam_id}] DB/Processing error: {inner_e}")
                except Exception as e:
                    print(f"[{cam_id}] Inference error: {e}")
                finally:
                    # Always mark last cycle time even on error, so we don't infinite-loop on a bad frame
                    cam_state['last_detect_time'] = time.time()
                    cam_state['inference_active'] = False
                    
            threading.Thread(target=run_inference, args=(orig_frame,), daemon=True).start()

        # Draw UI on frame (stays smooth at current FPS)
        for face in cam_state['last_detected_faces']:
            box = face.bbox.astype(int)
            m_code = getattr(face, 'match_code', None)
            score = getattr(face, 'match_score', 0.0)
            if score is None: score = 0.0
            color = (0, 255, 0) if m_code else (0, 0, 255)
            if m_code:
                with data_lock: n = known_data_global.get(m_code, {}).get("name", "Unknown")
                label = f"{n} ({score:.2f})"
            else:
                label = f"Unknown ({score:.2f})"
            cv2.rectangle(frame, (box[0], box[1]), (box[2], box[3]), color, 2)
            cv2.putText(frame, label, (box[0], box[1] - 10), 0, 0.7, color, 2)

        cv2.putText(frame, f"{cam_name} | LIVE", (10, 30), 0, 0.6, (0, 255, 255), 2)
        
        r_enc, buf = cv2.imencode('.jpg', frame, [cv2.IMWRITE_JPEG_QUALITY, 80])
        if r_enc:
            with frame_lock:
                current_frames[cam_id] = frame
                current_jpeg_frames[cam_id] = buf.tobytes()
            # Signal the video feed that a new frame is ready!
            with frame_condition:
                frame_condition.notify_all()
        
        # Small sleep to yield CPU
        time.sleep(0.005)

    capturer.stop()

def global_manager_loop():
    global running, global_att_manager, known_data_global, match_dict_global, stats_data
    
    db_manager = DatabaseManager()
    db_manager.connect()
    
    with att_lock:
        global_att_manager = AttendanceManager(db_manager)
    
    known_data_global = load_known_faces(db_manager)
    match_dict_global = {code: data['embedding'] for code, data in known_data_global.items()}
    stats_data["total_employees"] = len(known_data_global)
    update_today_entries_stat()  # Initial today count
    
    loop_count = 0
    # Manager loop to handle exits + keep stats fresh
    while running:
        if system_started:
            with att_lock:
                if global_att_manager:
                    global_att_manager.check_for_exits()
        # Refresh today's entry count every 30 iterations (~30 seconds)
        loop_count += 1
        if loop_count % 30 == 0:
            update_today_entries_stat()
        time.sleep(1.0)
        
    db_manager.close()

if __name__ == "__main__":
    # Ensure key directories exist
    for _dir in ['captures', 'recordings']:
        _path = os.path.join(os.path.dirname(os.path.abspath(__file__)), _dir)
        if not os.path.exists(_path):
            os.makedirs(_path)
    
    manager_thread = threading.Thread(target=global_manager_loop, daemon=True)
    manager_thread.start()
    
    # If system was started previously, kick off camera threads
    if system_started:
        print("System was previously ONLINE. Resuming background monitoring...")
        stats_data["status"] = "Online"
        for cam_info in get_current_cameras():
            t = threading.Thread(target=camera_worker, args=(cam_info,), daemon=True)
            t.start()
    
    print("Backend API server starting on http://0.0.0.0:8000")
    app.run(host="0.0.0.0", port=8000, threaded=True)
