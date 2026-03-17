-- Table: employee_faces
-- Stores employee information and their encoded face embedding.
-- Note: 'face_embedding' uses MEMO (LongText) to store large vectors.

CREATE TABLE employee_faces (
    id AUTOINCREMENT PRIMARY KEY,
    employee_code TEXT(50),
    name TEXT(100),
    face_embedding MEMO
);

-- Table: attendance_logs
-- Stores entry and exit logs with calculated duration.

CREATE TABLE attendance_logs (
    id AUTOINCREMENT PRIMARY KEY,
    employee_code TEXT(50),
    camera_name TEXT(50),
    entry_time DATETIME,
    exit_time DATETIME,
    total_duration_seconds DOUBLE,
    capture_path TEXT(255),
    video_path TEXT(255)
);
