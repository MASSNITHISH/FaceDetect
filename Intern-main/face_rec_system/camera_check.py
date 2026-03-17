import cv2
import sys

def check_cameras(max_tested=5):
    print(f"Checking camera indices 0 to {max_tested-1}...")
    available_cameras = []
    for i in range(max_tested):
        cap = cv2.VideoCapture(i)
        if cap is not None and cap.isOpened():
            print(f"Camera index {i} is AVAILABLE.")
            ret, frame = cap.read()
            if ret:
                print(f" - Succesfully read frame from camera {i}.")
                available_cameras.append(i)
            else:
                print(f" - Could NOT read frame from camera {i}.")
            cap.release()
        else:
            print(f"Camera index {i} is NOT available.")
    
    if not available_cameras:
        print("\nNo working cameras found!")
    else:
        print(f"\nFound {len(available_cameras)} working camera(s): {available_cameras}")

if __name__ == "__main__":
    check_cameras()
