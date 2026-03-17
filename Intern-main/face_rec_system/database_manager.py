import sys
import os
# Ensure current dir is in path if run directly (though usually imported)
sys.path.append(os.path.dirname(os.path.abspath(__file__)))

from config import Config
import pyodbc
import datetime

class DatabaseManager:
    def __init__(self):
        self.db_path = Config.DB_PATH
        self.conn_str = (
            r"DRIVER={Microsoft Access Driver (*.mdb, *.accdb)};"
            r"DBQ=" + self.db_path + ";"
        )
        self.conn = None
        self.cursor = None

    def check_drivers(self):
        """
        Helper to list available ODBC drivers.
        """
        print("Available ODBC Drivers:")
        for driver in pyodbc.drivers():
            print(f" - {driver}")

    def connect(self):
        try:
            self.conn = pyodbc.connect(self.conn_str)
            self.cursor = self.conn.cursor()
            print(f"Connected to database: {self.db_path}")
            self._create_tables_if_not_exist()
        except pyodbc.Error as e:
            print(f"Error connecting to database: {e}")
            self.check_drivers()
            print("------------------------------------------------")
            print("TROUBLESHOOTING:")
            print("1. Ensure 'attendance_system.accdb' exists in the folder.")
            print("2. Install 'Microsoft Access Database Engine 2016 Redistributable'.")
            print("------------------------------------------------")
            raise

    def _create_tables_if_not_exist(self):
        # Employee Faces Table
        try:
            self.cursor.execute("SELECT TOP 1 * FROM employee_faces")
        except:
            print("Creating 'employee_faces' table...")
            self.cursor.execute("""
                CREATE TABLE employee_faces (
                    id AUTOINCREMENT PRIMARY KEY,
                    employee_code TEXT(50),
                    name TEXT(100),
                    face_embedding MEMO
                )
            """)
            self.conn.commit()

        # Attendance Logs Table
        try:
            self.cursor.execute("SELECT TOP 1 * FROM attendance_logs")
            # Table exists, check for missing columns
            cols = [column.column_name for column in self.cursor.columns(table='attendance_logs')]
            if 'capture_path' not in cols:
                self.cursor.execute("ALTER TABLE attendance_logs ADD COLUMN capture_path TEXT(255)")
            if 'video_path' not in cols:
                self.cursor.execute("ALTER TABLE attendance_logs ADD COLUMN video_path TEXT(255)")
            self.conn.commit()
        except:
            print("Creating 'attendance_logs' table...")
            self.cursor.execute("""
                CREATE TABLE attendance_logs (
                    id AUTOINCREMENT PRIMARY KEY,
                    employee_code TEXT(50),
                    camera_name TEXT(50),
                    entry_time DATETIME,
                    exit_time DATETIME,
                    total_duration_seconds DOUBLE,
                    capture_path TEXT(255),
                    video_path TEXT(255)
                )
            """)
            self.conn.commit()

        # System Users Table
        try:
            self.cursor.execute("SELECT TOP 1 * FROM system_users")
        except:
            print("Creating 'system_users' table...")
            self.cursor.execute("""
                CREATE TABLE system_users (
                    id AUTOINCREMENT PRIMARY KEY,
                    username TEXT(50),
                    email TEXT(100),
                    password TEXT(100),
                    role TEXT(20)
                )
            """)
            self.conn.commit()
            
            # Seed default admin
            admin_user = getattr(Config, 'ADMIN_USERNAME', 'admin')
            admin_email = getattr(Config, 'ADMIN_EMAIL', 'admin@security.com')
            admin_pass = getattr(Config, 'ADMIN_PASSWORD', 'password123')
            
            self.cursor.execute("""
                INSERT INTO system_users (username, email, password, role)
                VALUES (?, ?, ?, ?)
            """, (admin_user, admin_email, admin_pass, 'admin'))
            self.conn.commit()

    def add_employee(self, employee_code, name, embedding_str):
        try:
            # Check if employee already exists
            self.cursor.execute("SELECT count(*) FROM employee_faces WHERE employee_code = ?", (employee_code,))
            if self.cursor.fetchone()[0] > 0:
                # Update name and embedding if already exists
                self.cursor.execute("""
                    UPDATE employee_faces 
                    SET name = ?, face_embedding = ?
                    WHERE employee_code = ?
                """, (name, embedding_str, employee_code))
                self.conn.commit()
                print(f"Employee {name} ({employee_code}) updated.")
                return True
            
            self.cursor.execute("""
                INSERT INTO employee_faces (employee_code, name, face_embedding)
                VALUES (?, ?, ?)
            """, (employee_code, name, embedding_str))
            self.conn.commit()
            print(f"Employee {name} ({employee_code}) added successfully.")
            return True
        except Exception as e:
            print(f"Error adding/updating employee: {e}")
            return False

    def get_all_employees(self):
        try:
            self.cursor.execute("SELECT employee_code, name, face_embedding FROM employee_faces")
            return self.cursor.fetchall()
        except Exception as e:
            print(f"Error fetching employees: {e}")
            return []

    def log_attendance_entry(self, employee_code, camera_name, capture_path=None, video_path=None):
        # We handle the 'session' logic in AttendanceManager, here we just insert the specific record
        # However, the requirement says "Continuously update last_seen... If not detected for 30s -> mark exit".
        # So we likely will insert a record on ENTRY, and update it on EXIT.
        
        # Actually, simpler: Insert new record on Entry with Entry Time.
        # Return the ID of this log to update it later.
        try:
            now = datetime.datetime.now()
            self.cursor.execute("""
                INSERT INTO attendance_logs (employee_code, camera_name, entry_time, capture_path, video_path)
                VALUES (?, ?, ?, ?, ?)
            """, (employee_code, camera_name, now, capture_path, video_path))
            self.conn.commit()
            
            # Get the generated ID
            self.cursor.execute("SELECT @@IDENTITY")
            row_id = self.cursor.fetchone()[0]
            return row_id
        except Exception as e:
            print(f"Error logging entry: {e}")
            return None

    def log_attendance_exit(self, log_id, exit_time, duration):
        try:
            self.cursor.execute("""
                UPDATE attendance_logs 
                SET exit_time = ?, total_duration_seconds = ?
                WHERE id = ?
            """, (exit_time, duration, log_id))
            self.conn.commit()
            print(f"Attendance log updated for ID {log_id}. Duration: {duration}s")
        except Exception as e:
            print(f"Error logging exit: {e}")

    def update_video_path(self, log_id, video_path):
        try:
            self.cursor.execute("""
                UPDATE attendance_logs
                SET video_path = ?
                WHERE id = ?
            """, (video_path, log_id))
            self.conn.commit()
            print(f"Video path updated for log {log_id}: {video_path}")
            return True
        except Exception as e:
            print(f"Error updating video path: {e}")
            return False

    def delete_employee(self, employee_code):
        try:
            # First delete related attendance logs
            self.cursor.execute("DELETE FROM attendance_logs WHERE employee_code = ?", (employee_code,))
            # Then delete the employee
            self.cursor.execute("DELETE FROM employee_faces WHERE employee_code = ?", (employee_code,))
            self.conn.commit()
            print(f"Employee {employee_code} and their logs deleted successfully.")
            return True
        except Exception as e:
            print(f"Error deleting employee: {e}")
            return False

    def authenticate_user(self, username, email, password):
        try:
            self.cursor.execute("""
                SELECT username, role FROM system_users 
                WHERE (username = ? OR email = ?) AND password = ?
            """, (username, email, password))
            return self.cursor.fetchone()
        except Exception as e:
            print(f"Auth error: {e}")
            return None

    def close(self):
        if self.conn:
            self.conn.close()
