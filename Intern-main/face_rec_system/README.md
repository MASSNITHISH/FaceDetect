# AI-based Face Recognition Attendance System

A production-grade CCTV Face Recognition Attendance and Movement Tracking System built with Python, InsightFace, and Microsoft Access.

## System Architecture

```mermaid
graph TD
    Config[config.py] --> Main[Main Application]
    Config --> DB[Database Manager]
    Config --> FaceRec[Face Recognition Module]
    Config --> AttMgr[Attendance Manager]
    
    Camera[Camera / RTSP] --> Main
    Main --> FaceRec
    Main --> AttMgr
    FaceRec --> |Embeddings| DB[MS Access Database]
    AttMgr --> |Logs| DB
    User[User] --> Reg[Registration Script]
    Reg --> |New Employee| DB
```

## Prerequisites

1.  **Python 3.8+**
2.  **Visual C++ Redistributable** (Required for OpenCV/InsightFace).
3.  **Microsoft Access Database Engine 2016 Redistributable**.
    *   **IMPORTANT**: If you use 64-bit Python, you MUST install the 64-bit Access Database Engine. If you use 32-bit Python, use the 32-bit Engine. Mismatch is the #1 cause of errors.
    *   Download: [Microsoft Access Database Engine 2016 Redistributable](https://www.microsoft.com/en-us/download/details.aspx?id=54920)

## Installation Implementation

1.  **Project Setup**:
    ```bash
    cd c:/intern/face_rec_system
    pip install -r requirements.txt
    ```

2.  **Database Setup**:
    *   Create a new file named `attendance_system.accdb` in `c:/intern/face_rec_system/`.
    *   The application will automatically create the tables on the first run.
    *   **Manual SQL Table Creation** (if needed): See `schema.sql` for the exact queries.

    **Table: employee_faces**
    ```sql
    CREATE TABLE employee_faces (
        id AUTOINCREMENT PRIMARY KEY,
        employee_code TEXT(50),
        name TEXT(100),
        face_embedding MEMO
    );
    ```

    **Table: attendance_logs**
    ```sql
    CREATE TABLE attendance_logs (
        id AUTOINCREMENT PRIMARY KEY,
        employee_code TEXT(50),
        camera_name TEXT(50),
        entry_time DATETIME,
        exit_time DATETIME,
        total_duration_seconds DOUBLE
    );
    ```

## Usage

### 1. Configure System
Edit `config.py` to set up your environment:
-   **CAMERA_SOURCES**: Configure one or more cameras (webcam indices like `0`, or RTSP URLs).
-   **SIMILARITY_THRESHOLD**: Adjust recognition sensitivity (Default: 0.6).
-   **INACTIVITY_TIMEOUT_SECONDS**: Set timeout for marking exit (Default: 30).

### 2. Register Employees
Capture faces to build the database.
```bash
python register_employee.py
```

### 3. Run Surveillance System
Start the main loop.
```bash
python main.py
```
*   **Key Controls**: Press `q` to exit.

## Notes

- The backend serves the web dashboard on `http://127.0.0.1:8000` (and exposes REST APIs + `/video_feed`).
- If `VIDEO_RECORDING_ENABLED = True`, a short clip is recorded on each **entry event** and linked in the dashboard.

## Troubleshooting

### ODBC Driver Not Found
**Error**: `('IM002', '[IM002] [Microsoft][ODBC Driver Manager] Data source name not found and no default driver specified')`
**Fix**:
1. Run `python` and execute `import pyodbc; print(pyodbc.drivers())`.
2. If distinct drivers are not listed, install the **Access Database Engine**.
3. Ensure your Python bitness matches the driver (check with `import struct; print(struct.calcsize("P") * 8)`).

### InsightFace Model Issues
**Error**: Download failure or slow start.
**Fix**: The first run downloads `buffalo_l` model (~300MB). Ensure stable internet. Manual download is possible by placing models in `~/.insightface/models/`.
