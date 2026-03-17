import os

class Config:
    # Database Settings
    BASE_DIR = os.path.dirname(os.path.abspath(__file__))
    DB_NAME = "attendance_system.accdb"
    DB_PATH = os.path.join(BASE_DIR, DB_NAME)
    
    # Video/Media Settings
    VIDEO_STORAGE_DIR = os.path.join(BASE_DIR, "recordings")
    VIDEO_RECORDING_ENABLED = True
    RECORDING_DURATION_SECONDS = 10
    
    # Face Recognition Settings
    DETECTION_MODEL = 'buffalo_l'    # Reverted to Large model for compatibility with existing registered faces
    SIMILARITY_THRESHOLD = 0.45      # Keep threshold for easy recognition
    DETECTION_SIZE = (640, 640)      # Increased from 320 for better detection at distance
    # Process face detection continuously sequentially to track faces smoothly in real-time
    DETECTION_INTERVAL_SECONDS = 0.1
    
    # Camera Latency Settings
    BUFFER_SIZE = 1               # Minimum buffer to prevent lag/delay
    DESIRED_FPS = 60                # Target capture rate
    FRAME_SKIP_RATE = 1             # Process every frame if possible
    
    # Attendance Settings
    INACTIVITY_TIMEOUT_SECONDS = 5  # Reduced from 30 to 5 seconds for faster exit detection during testing
    ENTRY_COOLDOWN_SECONDS = 60  # Cooldown before logging a new entry for the same person
    
    # Camera Settings
    # Use 0 for webcam, or a string for RTSP URL
    # Example: "rtsp://admin:password@192.168.1.100:554/stream"
    # Set to an RTSP URL for the IP camera. Replace path/credentials if required.
    # Primary camera IP: 192.168.2.37
    # List of cameras to run concurrently
    CAMERA_SOURCES = [
        {"id": "cam_0", "name": "Main Entrance", "source": 0},
        {"id": "cam_1", "name": "Back Door", "source": 1},
        {"id": "cam_2", "name": "Hallway A", "source": 2},
        {"id": "cam_3", "name": "Hallway B", "source": 3},
    ]
    # If the camera requires authentication, set username/password below.
    # Leave empty ("") if no authentication is required.
    CAMERA_USERNAME = "admin"
    CAMERA_PASSWORD = "Admin@123"

    # Admin Dashboard Credentials
    ADMIN_USERNAME = "admin"
    ADMIN_EMAIL = "admin@security.com"
    ADMIN_PASSWORD = "password123"
    
    # System Settings
    RECONNECT_DELAY = 2 # Seconds
    LOG_LEVEL = "INFO"
