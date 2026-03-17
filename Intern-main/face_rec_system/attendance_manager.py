import sys
import os
# Ensure the current directory is in sys.path
sys.path.append(os.path.dirname(os.path.abspath(__file__)))

from config import Config
import datetime
import threading

class AttendanceManager:
    def __init__(self, db_manager):
        self.db_manager = db_manager
        # active_sessions: {employee_code: {'log_id': int, 'entry_time': datetime, 'last_seen': datetime}}
        self.active_sessions = {}
        self.completed_sessions = {} # {employee_code: last_exit_time}
        self.exit_threshold_seconds = Config.INACTIVITY_TIMEOUT_SECONDS
        self.entry_cooldown_seconds = getattr(Config, 'ENTRY_COOLDOWN_SECONDS', 60)
        self.lock = threading.Lock()

    def set_inactivity_timeout(self, seconds):
        self.exit_threshold_seconds = seconds
        print(f"AttendanceManager: Inactivity timeout updated to {seconds}s")

    def process_detection(self, employee_code, camera_name, frame=None):
        now = datetime.datetime.now()

        with self.lock:
            if employee_code not in self.active_sessions:
                # Check cooldown
                if employee_code in self.completed_sessions:
                    last_exit = self.completed_sessions[employee_code]
                    if (now - last_exit).total_seconds() < self.entry_cooldown_seconds:
                        return # Ignore, still in cooldown

                # Employee First Detected -> Log Entry
                print(f"[ENTRY] {employee_code} at {now}")
                
                capture_path = None
                if frame is not None:
                    try:
                        import cv2
                        captures_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "captures")
                        if not os.path.exists(captures_dir):
                            os.makedirs(captures_dir)
                        
                        filename = f"{employee_code}_{now.strftime('%Y%m%d_%H%M%S')}.jpg"
                        capture_path = os.path.join(captures_dir, filename)
                        cv2.imwrite(capture_path, frame)
                        print(f"Captured footage to: {capture_path}")
                    except Exception as e:
                        print(f"Error capturing frame: {e}")

                log_id = self.db_manager.log_attendance_entry(employee_code, camera_name, capture_path)
                
                if log_id:
                    self.active_sessions[employee_code] = {
                        'log_id': log_id,
                        'entry_time': now,
                        'last_seen': now
                    }
                    return log_id
            else:
                # Employee Already Active -> Update Last Seen
                self.active_sessions[employee_code]['last_seen'] = now
        return None

    def attach_video_to_log(self, log_id, video_path):
        with self.lock:
            return self.db_manager.update_video_path(log_id, video_path)

    def check_for_exits(self):
        """
        Check if any active employee hasn't been seen for > 30 seconds.
        """
        now = datetime.datetime.now()
        to_remove = []

        with self.lock:
            for emp_code, session in self.active_sessions.items():
                last_seen = session['last_seen']
                time_diff = (now - last_seen).total_seconds()

                if time_diff > self.exit_threshold_seconds:
                    # Employee Exited
                    exit_time = last_seen  # The actual exit time was the last time we saw them
                    duration = (exit_time - session['entry_time']).total_seconds()
                    
                    print(f"[EXIT] {emp_code}. Duration: {duration}s")
                    self.db_manager.log_attendance_exit(session['log_id'], exit_time, duration)
                    
                    # Add to completed sessions for cooldown tracking
                    self.completed_sessions[emp_code] = exit_time
                    to_remove.append(emp_code)

            for emp_code in to_remove:
                del self.active_sessions[emp_code]
            
            # Memory Cleanup: Remove old completed sessions from memory
            stale_codes = [code for code, exit_time in self.completed_sessions.items() 
                           if (now - exit_time).total_seconds() > self.entry_cooldown_seconds * 2]
            for code in stale_codes:
                del self.completed_sessions[code]

