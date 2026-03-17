import sys
import os
# Ensure the current directory is in sys.path
sys.path.append(os.path.dirname(os.path.abspath(__file__)))

from config import Config
from insightface.app import FaceAnalysis
import numpy as np
import cv2

class FaceRecognizer:
    def __init__(self, threshold=None):
        self.threshold = threshold if threshold is not None else Config.SIMILARITY_THRESHOLD
        model_name = Config.DETECTION_MODEL
        # Initialize InsightFace with only required modules for speed
        # ctx_id=0 for GPU, -1 for CPU. 
        self.app = FaceAnalysis(name=model_name, allowed_modules=['detection', 'recognition'])
        self.app.prepare(ctx_id=0, det_size=Config.DETECTION_SIZE)
        print(f"Face Analysis App initialized with model: {model_name} (Size: {Config.DETECTION_SIZE})")

    def extract_embedding(self, image):
        """
        Detects face and extracts embedding from the image.
        Assumes single face in registration image.
        """
        if image is None:
            print("Input image is None during embedding extraction.")
            return None
            
        faces = self.app.get(image)
        if len(faces) == 0:
            print("No face detected during extraction.")
            return None
        
        # If multiple faces, pick the largest one (center-most/closest)
        if len(faces) > 1:
            print(f"Multiple faces ({len(faces)}) detected. Selecting the largest one.")
            # Sort by face area in descending order
            faces = sorted(faces, key=lambda x: (x.bbox[2]-x.bbox[0])*(x.bbox[3]-x.bbox[1]), reverse=True)
            
        return faces[0].embedding

    def detect_faces(self, frame):
        """
        Detects all faces in a frame and returns them.
        """
        return self.app.get(frame)

    def compute_similarity(self, embedding1, embedding2):
        """
        Computes Cosine Similarity between two embeddings.
        """
        sim = np.dot(embedding1, embedding2) / (np.linalg.norm(embedding1) * np.linalg.norm(embedding2) + 1e-6)
        return sim

    def match_face(self, target_embedding, known_embeddings_dict):
        """
        Matches a target embedding against a dictionary of known embeddings using vectorized operations.
        known_embeddings_dict: {employee_code: embedding_array}
        Returns: (employee_code, similarity_score) or (None, best_score)
        """
        if not known_embeddings_dict:
            return None, 0.0

        codes = list(known_embeddings_dict.keys())
        # Convert dict values to a single numpy matrix for speed
        db_embeddings = np.array([known_embeddings_dict[code] for code in codes])
        
        # Vectorized Cosine Similarity
        dot_products = np.dot(db_embeddings, target_embedding)
        db_norms = np.linalg.norm(db_embeddings, axis=1)
        target_norm = np.linalg.norm(target_embedding)
        
        similarities = dot_products / (db_norms * target_norm + 1e-6)
        
        best_idx = np.argmax(similarities)
        best_score = similarities[best_idx]
        best_code = codes[best_idx]

        if best_score >= self.threshold:
            return best_code, float(best_score)
        else:
            return None, float(best_score)
