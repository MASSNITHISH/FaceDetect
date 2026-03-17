import cv2
import numpy as np
import sys
import os
import time
import argparse
import tkinter as tk
from tkinter import filedialog, messagebox, ttk
from urllib.parse import urlparse, urlunparse, quote
import requests

# Ensure the current directory is in sys.path
sys.path.append(os.path.dirname(os.path.abspath(__file__)))

from database_manager import DatabaseManager
from face_recognizer import FaceRecognizer
from config import Config

class RegistrationModal(tk.Tk):
    def __init__(self, db, fr, emp_code, name):
        super().__init__()
        self.db = db
        self.fr = fr
        self.emp_code = emp_code
        self.name = name
        
        self.title(f"Face Registration - {name}" if name else "Face Registration")
        self.geometry("450x300")
        self.configure(padx=20, pady=20)
        
        self.create_widgets()

    def create_widgets(self):
        title_font = ("Arial", 14, "bold")
        
        lbl_title = tk.Label(self, text=f"Register Face for:\n{self.name} ({self.emp_code})", font=title_font)
        lbl_title.pack(pady=10)
        
        lbl_inst = tk.Label(self, text="Select method to extract face embedding:")
        lbl_inst.pack(pady=5)
        
        btn_frame = tk.Frame(self)
        btn_frame.pack(pady=10, fill=tk.X)
        
        btn_img = ttk.Button(btn_frame, text="1. Load from Image File", command=self.load_image)
        btn_img.pack(fill=tk.X, pady=2)
        
        btn_folder = ttk.Button(btn_frame, text="2. Load from Folder (Best)", command=self.load_folder)
        btn_folder.pack(fill=tk.X, pady=2)
        
        btn_webcam = ttk.Button(btn_frame, text="3. Capture Webcam", command=self.capture_webcam)
        btn_webcam.pack(fill=tk.X, pady=2)

        btn_ip = ttk.Button(btn_frame, text="4. Capture IP Camera", command=self.capture_ip)
        btn_ip.pack(fill=tk.X, pady=2)

    def save_embedding(self, embedding):
        if embedding is not None:
            embedding_str = ",".join(map(str, embedding.tolist()))
            success = self.db.add_employee(self.emp_code, self.name, embedding_str)
            if success:
                # Notify main system to refresh
                try:
                    requests.post("http://127.0.0.1:8000/refresh", timeout=1)
                except:
                    pass
                messagebox.showinfo("Success", f"Registration complete for {self.name}!")
                self.destroy()
            else:
                messagebox.showerror("Database Error", "Failed to save registration to database.")
        else:
            messagebox.showwarning("Failed", "No valid face embedding could be extracted.")

    def load_image(self):
        img_path = filedialog.askopenfilename(title="Select Face Image", filetypes=[("Image Files", "*.jpg *.jpeg *.png *.bmp")])
        if img_path:
            img = cv2.imread(img_path)
            if img is not None:
                embedding = self.fr.extract_embedding(img)
                self.save_embedding(embedding)
            else:
                messagebox.showerror("Error", "Could not read selected image.")

    def load_folder(self):
        folder_path = filedialog.askdirectory(title="Select Folder with Face Images")
        if folder_path:
            image_extensions = ('.jpg', '.jpeg', '.png', '.bmp', '.tiff')
            image_files = [f for f in os.listdir(folder_path) if f.lower().endswith(image_extensions)]
            
            if not image_files:
                messagebox.showerror("Error", "No valid images found in folder.")
                return
                
            embeddings = []
            for filename in image_files:
                full_path = os.path.join(folder_path, filename)
                img = cv2.imread(full_path)
                if img is not None:
                    emb = self.fr.extract_embedding(img)
                    if emb is not None:
                        embeddings.append(emb)
                        
            if embeddings:
                embedding = np.mean(embeddings, axis=0)
                messagebox.showinfo("Extracted", f"Extracted and averaged {len(embeddings)} face(s).")
                self.save_embedding(embedding)
            else:
                messagebox.showerror("Error", "No faces could be detected in any of the images.")

    def capture_webcam(self):
        self.withdraw()  # Hide modal
        cap = cv2.VideoCapture(0)
        if not cap.isOpened():
            messagebox.showerror("Error", "Could not open webcam.")
            self.deiconify()
            return

        messagebox.showinfo("Instructions", "Press 's' to save face, 'q' to quit without saving.")
        embedding = None
        while True:
            ret, frame = cap.read()
            if not ret:
                break
            cv2.imshow("Register Face", frame)
            key = cv2.waitKey(1) & 0xFF
            if key == ord('s'):
                embedding = self.fr.extract_embedding(frame)
                if embedding is not None:
                    break
                else:
                    print("No face detected, try again.")
            elif key == ord('q'):
                break
                
        cap.release()
        cv2.destroyAllWindows()
        self.deiconify()
        
        if embedding is not None:
            self.save_embedding(embedding)

    def capture_ip(self):
        self.withdraw()
        sources = getattr(Config, 'CAMERA_SOURCES', [{"source": getattr(Config, 'CAMERA_SOURCE', 0)}])
        
        def add_credentials(src):
            if getattr(Config, 'CAMERA_USERNAME', None) and getattr(Config, 'CAMERA_PASSWORD', None):
                try:
                    p = urlparse(str(src))
                    user = Config.CAMERA_USERNAME
                    pwd = quote(Config.CAMERA_PASSWORD, safe='')
                    netloc = f"{user}:{pwd}@{p.hostname}"
                    if p.port:
                        netloc += f":{p.port}"
                    return urlunparse((p.scheme, netloc, p.path or "", p.params, p.query, p.fragment))
                except Exception:
                    pass
            return src

        def open_capture_with_timeout(src, timeout=8):
            start = time.time()
            cap = cv2.VideoCapture(src)
            while True:
                if not cap.isOpened():
                    if time.time() - start > timeout:
                        cap.release()
                        return None
                    time.sleep(0.5)
                    continue
                ret, _ = cap.read()
                if ret:
                    return cap
                if time.time() - start > timeout:
                    cap.release()
                    return None
                time.sleep(0.5)

        cap = None
        for i, cam_info in enumerate(sources, 1):
            raw_source = cam_info.get("source", cam_info) if isinstance(cam_info, dict) else cam_info
            source = add_credentials(raw_source)
            cap = open_capture_with_timeout(source, timeout=8)
            if cap is not None:
                break
        
        if cap is None:
            messagebox.showerror("Error", "Could not connect to any IP camera.")
            self.deiconify()
            return

        messagebox.showinfo("Instructions", "Press 's' to save face, 'q' to quit.")
        embedding = None
        while True:
            ret, frame = cap.read()
            if not ret:
                break
            cv2.imshow("Register Face (IP Camera)", frame)
            key = cv2.waitKey(1) & 0xFF
            if key == ord('s'):
                embedding = self.fr.extract_embedding(frame)
                if embedding is not None:
                    break
            elif key == ord('q'):
                break

        cap.release()
        cv2.destroyAllWindows()
        self.deiconify()
        
        if embedding is not None:
            self.save_embedding(embedding)


def main():
    db = DatabaseManager()
    try:
        db.connect()
    except Exception as e:
        print("Could not connect to database. Ensure 'attendance_system.accdb' exists.")
        return

    fr = FaceRecognizer()
    
    parser = argparse.ArgumentParser(description="Employee Face Registration")
    parser.add_argument("--code", type=str, help="Employee code")
    parser.add_argument("--name", type=str, help="Employee name")
    args = parser.parse_args()

    # Create proper interactive input if missing (should not happen from flutter web UI)
    code = args.code if args.code else input("Enter Employee Code: ").strip()
    name = args.name if args.name else input("Enter Employee Name: ").strip()
    
    app = RegistrationModal(db, fr, code, name)
    # Important: lift window so it's visible on top
    app.lift()
    app.attributes('-topmost',True)
    app.after_idle(app.attributes,'-topmost',False)
    
    app.mainloop()

if __name__ == "__main__":
    main()
