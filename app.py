from flask import Flask, request, jsonify, render_template, session, redirect, send_from_directory, Response
from werkzeug.security import generate_password_hash, check_password_hash
from werkzeug.utils import secure_filename
from io import BytesIO
from flask import send_file
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment
import sqlite3
import os
import uuid
import json
import base64
import re
from datetime import datetime, timedelta
try:
    import cv2
    import numpy as np
    CV2_AVAILABLE = True
except ImportError:
    CV2_AVAILABLE = False

# Optional Flask-Mail (graceful degradation if not installed / not configured)
try:
    from flask_mail import Mail, Message as MailMessage
    MAIL_AVAILABLE = True
except ImportError:
    MAIL_AVAILABLE = False

app = Flask(__name__)
app.secret_key = os.environ.get("SECRET_KEY", "change-this-secret-key")
CUSTOM_DOMAIN = os.environ.get("CUSTOM_DOMAIN", "gatepass.dpcoe.ac.in")
BASE_DIR = os.path.dirname(os.path.abspath(__file__))

# Use Render's persistent disk (/data) in production and the project directory locally.
# Never silently fall back to an ephemeral app directory when a volume was requested.
_render_vol = os.environ.get("RENDER_VOLUME_PATH", "").strip()
if _render_vol and not os.path.isdir(_render_vol):
    raise RuntimeError(
        f"RENDER_VOLUME_PATH is set to {_render_vol!r}, but that persistent volume is not mounted. "
        "Refusing to store database data on ephemeral application storage."
    )

DATA_DIR = _render_vol or BASE_DIR
DB_PATH = os.path.join(DATA_DIR, "hostel.db")
UPLOAD_DIR = os.path.join(DATA_DIR, "uploads", "student_photos")
os.makedirs(UPLOAD_DIR, exist_ok=True)

ALLOWED_EXTENSIONS = {"jpg", "jpeg", "png", "webp"}

# YuNet face detector and SFace face recognizer (keep these files in ./models)
MODEL_DIR = os.path.join(BASE_DIR, "models")
YUNET_MODEL_PATH = os.path.join(MODEL_DIR, "face_detection_yunet_2023mar.onnx")
SFACE_MODEL_PATH = os.path.join(MODEL_DIR, "face_recognition_sface_2021dec.onnx")
FACE_MATCH_THRESHOLD = float(os.environ.get("FACE_MATCH_THRESHOLD", "0.363"))

# ---------------------------------------------------------------------------
# Flask-Mail configuration (set environment variables to enable)
# ---------------------------------------------------------------------------
app.config["MAIL_SERVER"] = os.environ.get("MAIL_SERVER", "smtp.gmail.com")
app.config["MAIL_PORT"] = int(os.environ.get("MAIL_PORT", 587))
app.config["MAIL_USE_TLS"] = os.environ.get("MAIL_USE_TLS", "true").lower() == "true"
app.config["MAIL_USERNAME"] = os.environ.get("MAIL_USERNAME", "")
app.config["MAIL_PASSWORD"] = os.environ.get("MAIL_PASSWORD", "")
app.config["MAIL_DEFAULT_SENDER"] = os.environ.get("MAIL_USERNAME", "noreply@gatepass.dpcoe.ac.in")
CONTACT_RECIPIENT = os.environ.get("CONTACT_RECIPIENT", os.environ.get("MAIL_USERNAME", ""))

mail = Mail(app) if MAIL_AVAILABLE else None


@app.context_processor
def inject_domain_context():
    return {"custom_domain": CUSTOM_DOMAIN}


# ---------------------------------------------------------------------------
# Security headers
# ---------------------------------------------------------------------------
@app.after_request
def add_security_headers(response):
    response.headers["X-Frame-Options"] = "SAMEORIGIN"
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["Referrer-Policy"] = "strict-origin-when-cross-origin"
    response.headers["Permissions-Policy"] = "geolocation=(self), camera=(self), microphone=()"
    # Allow inline scripts/styles required by the SPA + CDN resources
    response.headers["Content-Security-Policy"] = (
        "default-src 'self'; "
        "script-src 'self' 'unsafe-inline' https://unpkg.com https://cdnjs.cloudflare.com "
        "https://www.googletagmanager.com https://www.google-analytics.com; "
        "style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; "
        "font-src 'self' https://fonts.gstatic.com; "
        "img-src 'self' data: blob: https:; "
        "connect-src 'self' https://www.google-analytics.com https://region1.google-analytics.com; "
        "frame-ancestors 'none';"
    )
    response.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"
    return response


# ---------------------------------------------------------------------------
# Database helpers
# ---------------------------------------------------------------------------
def db():
    conn = sqlite3.connect(DB_PATH, timeout=30)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("PRAGMA busy_timeout = 30000")
    return conn


def init_db():
    conn = db()
    conn.executescript("""
    CREATE TABLE IF NOT EXISTS students (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id TEXT UNIQUE NOT NULL,
        name TEXT NOT NULL,
        room TEXT NOT NULL,
        block TEXT NOT NULL DEFAULT '',
        floor TEXT NOT NULL DEFAULT '',
        branch TEXT NOT NULL,
        contact TEXT NOT NULL,
        email TEXT NOT NULL,
        password_hash TEXT NOT NULL,
        photo_path TEXT,
        created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS gatepasses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        gatepass_id TEXT UNIQUE NOT NULL,
        student_id TEXT NOT NULL,
        purpose TEXT NOT NULL,
        leave_date TEXT NOT NULL,
        leave_time TEXT NOT NULL,
        days INTEGER NOT NULL,
        return_date TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'Pending',
        denial_reason TEXT,
        created_at TEXT NOT NULL,
        approved_at TEXT,
        FOREIGN KEY(student_id) REFERENCES students(student_id) ON DELETE CASCADE
    );

    CREATE TABLE IF NOT EXISTS movements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        gatepass_id TEXT NOT NULL,
        student_id TEXT NOT NULL,
        event_type TEXT NOT NULL,
        event_time TEXT NOT NULL,
        latitude REAL,
        longitude REAL,
        photo_verified INTEGER DEFAULT 0,
        remark TEXT,
        recorded_by TEXT DEFAULT 'guard',
        FOREIGN KEY(gatepass_id) REFERENCES gatepasses(gatepass_id) ON DELETE CASCADE
    );

    CREATE TABLE IF NOT EXISTS emergencies (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id TEXT NOT NULL,
        message TEXT NOT NULL,
        latitude REAL,
        longitude REAL,
        created_at TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'NEW',
        FOREIGN KEY(student_id) REFERENCES students(student_id) ON DELETE CASCADE
    );

    CREATE TABLE IF NOT EXISTS password_resets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id TEXT NOT NULL,
        token TEXT NOT NULL,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        used INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY(student_id) REFERENCES students(student_id) ON DELETE CASCADE
    );
    """)

    # Safe migrations for existing databases
    migrations = [
        "ALTER TABLE movements ADD COLUMN remark TEXT",
        "ALTER TABLE movements ADD COLUMN recorded_by TEXT DEFAULT 'guard'",
        "ALTER TABLE students ADD COLUMN block TEXT DEFAULT ''",
        "ALTER TABLE students ADD COLUMN floor TEXT DEFAULT ''",
        """CREATE TABLE IF NOT EXISTS password_resets (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            student_id TEXT NOT NULL,
            token TEXT NOT NULL,
            created_at TEXT NOT NULL,
            expires_at TEXT NOT NULL,
            used INTEGER NOT NULL DEFAULT 0,
            FOREIGN KEY(student_id) REFERENCES students(student_id) ON DELETE CASCADE
        )""",
    ]
    for sql in migrations:
        try:
            conn.execute(sql)
        except sqlite3.OperationalError:
            pass

    conn.commit()
    conn.close()


def student_from_session():
    sid = session.get("student_id")
    if not sid:
        return None
    conn = db()
    row = conn.execute("SELECT * FROM students WHERE student_id=?", (sid,)).fetchone()
    conn.close()
    return row


def warden_required():
    return session.get("role") == "warden"


def watchman_or_warden_required():
    return session.get("role") in ("watchman", "warden")


def student_required():
    return session.get("role") == "student" and session.get("student_id")


def allowed_file(filename):
    return "." in filename and filename.rsplit(".", 1)[1].lower() in ALLOWED_EXTENSIONS


def save_base64_image(data_url, student_id):
    if not data_url:
        return None
    match = re.match(r"^data:image/(png|jpeg|jpg|webp);base64,(.+)$", data_url)
    if not match:
        return None
    ext = "jpg" if match.group(1) in ("jpeg", "jpg") else match.group(1)
    try:
        raw = base64.b64decode(match.group(2))
        filename = secure_filename(f"{student_id}_{uuid.uuid4().hex}.{ext}")
        path = os.path.join(UPLOAD_DIR, filename)
        with open(path, "wb") as f:
            f.write(raw)
        return os.path.relpath(path, BASE_DIR).replace("\\", "/")
    except Exception:
        return None


def face_signature(image_path):
    """Detect and normalize a face using OpenCV Haar Cascade."""

    if not CV2_AVAILABLE:
        print("ERROR: OpenCV is not available.")
        return None

    img = cv2.imread(image_path)

    if img is None:
        print("ERROR: Could not read image:", image_path)
        return None

    # Resize very large images for consistent processing.
    height, width = img.shape[:2]
    if width > 1200:
        scale = 1200 / width
        img = cv2.resize(
            img,
            (int(width * scale), int(height * scale))
        )

    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)

    # Improve contrast in poorly lit webcam images.
    gray = cv2.equalizeHist(gray)

    cascade_path = (
        cv2.data.haarcascades
        + "haarcascade_frontalface_default.xml"
    )

    detector = cv2.CascadeClassifier(cascade_path)

    if detector.empty():
        print("ERROR: Haar Cascade could not be loaded.")
        return None

    # More tolerant detection settings.
    faces = detector.detectMultiScale(
        gray,
        scaleFactor=1.05,
        minNeighbors=4,
        minSize=(40, 40)
    )

    if len(faces) == 0:
        print("WARNING: No face detected in:", image_path)
        return None

    # Select the largest detected face.
    x, y, w, h = max(
        faces,
        key=lambda face: face[2] * face[3]
    )

    face = gray[y:y+h, x:x+w]

    face = cv2.resize(face, (160, 160))
    face = cv2.equalizeHist(face)

    return face
def resolve_upload_path(stored_path):
    """Resolve a stored upload path for both local development and Render disk."""
    if not stored_path:
        return None
    if os.path.isabs(stored_path):
        return stored_path
    candidates = [os.path.join(BASE_DIR, stored_path), os.path.join(DATA_DIR, stored_path)]
    for candidate in candidates:
        if os.path.isfile(candidate):
            return candidate
    return candidates[0]


def extract_face_embedding(image_path):
    """Detect one face with YuNet and return its SFace feature vector."""
    if not CV2_AVAILABLE:
        return None, "OpenCV is not installed. Install opencv-python-headless."

    if not os.path.isfile(YUNET_MODEL_PATH) or not os.path.isfile(SFACE_MODEL_PATH):
        return None, "Face AI model files are missing. Check the project models folder."

    image = cv2.imread(image_path)
    if image is None:
        return None, "The image could not be opened. Please upload or capture it again."

    height, width = image.shape[:2]
    try:
        detector = cv2.FaceDetectorYN_create(
            YUNET_MODEL_PATH, "", (width, height), 0.8, 0.3, 5000
        )
        detector.setInputSize((width, height))
        _, faces = detector.detect(image)

        if faces is None or len(faces) == 0:
            return None, "No face detected. Face the camera directly with good lighting."
        if len(faces) > 1:
            return None, "More than one face detected. Only one person should be in the photo."

        recognizer = cv2.FaceRecognizerSF_create(SFACE_MODEL_PATH, "")
        aligned_face = recognizer.alignCrop(image, faces[0])
        feature = recognizer.feature(aligned_face)
        if feature is None or feature.size == 0:
            return None, "Could not extract facial features. Please try another photo."
        return feature.astype(np.float32), None
    except Exception as exc:
        app.logger.exception("Face model processing failed")
        return None, f"Face recognition could not process the image: {exc}"



def verify_face(registered_path, live_path):
    """Compare registered and live SFace embeddings using cosine similarity."""
    registered_feature, registered_error = extract_face_embedding(registered_path)
    if registered_feature is None:
        return False, "Registered photo: " + registered_error

    live_feature, live_error = extract_face_embedding(live_path)
    if live_feature is None:
        return False, "Live photo: " + live_error

    a = registered_feature.reshape(1, -1)
    b = live_feature.reshape(1, -1)
    denominator = float(np.linalg.norm(a) * np.linalg.norm(b))
    if denominator == 0:
        return False, "Face features could not be compared. Please try again."

    score = float(np.dot(a.ravel(), b.ravel()) / denominator)
    return score >= FACE_MATCH_THRESHOLD, (
        f"Face similarity score: {score:.3f} "
        f"(required: {FACE_MATCH_THRESHOLD:.3f})"
    )


def verify_student_live_photo(student_id, photo_data_url):
    """Verify a captured image against the student's own registration photo."""
    if not photo_data_url:
        return False, "A live camera photo is required for face verification."

    live_relative_path = save_base64_image(photo_data_url, "movement_" + str(student_id))
    if not live_relative_path:
        return False, "The live camera photo is invalid. Please capture it again."

    live_path = resolve_upload_path(live_relative_path)
    conn = db()
    student = conn.execute(
        "SELECT photo_path FROM students WHERE student_id=?", (student_id,)
    ).fetchone()
    conn.close()

    registered_path = resolve_upload_path(student["photo_path"]) if student and student["photo_path"] else None
    try:
        if not registered_path or not os.path.isfile(registered_path):
            return False, "The student's registered face photo was not found. Contact the warden."
        if not live_path or not os.path.isfile(live_path):
            return False, "The captured photo could not be saved. Please try again."
        return verify_face(registered_path, live_path)
    finally:
        # Do not retain every temporary gate camera capture after verification.
        try:
            if live_path and os.path.isfile(live_path):
                os.remove(live_path)
        except OSError:
            app.logger.warning("Could not remove temporary movement photo: %s", live_path)


# ---------------------------------------------------------------------------
# Page routes
# ---------------------------------------------------------------------------
@app.route("/")
def index():
    return render_template("index.html")


@app.route("/favicon.ico")
def favicon():
    return send_from_directory(
        os.path.join(app.root_path, "static"),
        "favicon.svg",
        mimetype="image/svg+xml"
    )


@app.route("/uploads/<path:filename>")
def uploaded_file(filename):
    return send_from_directory(os.path.join(BASE_DIR, "uploads"), filename)


@app.route("/privacy")
def privacy():
    return render_template("privacy.html")


@app.route("/terms")
def terms():
    return render_template("terms.html")


@app.route("/sitemap.xml")
def sitemap():
    pages = [
        {"loc": f"https://{CUSTOM_DOMAIN}/", "priority": "1.0", "changefreq": "weekly"},
        {"loc": f"https://{CUSTOM_DOMAIN}/privacy", "priority": "0.5", "changefreq": "monthly"},
        {"loc": f"https://{CUSTOM_DOMAIN}/terms", "priority": "0.5", "changefreq": "monthly"},
    ]
    xml = '<?xml version="1.0" encoding="UTF-8"?>\n'
    xml += '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
    for p in pages:
        xml += f"  <url>\n"
        xml += f"    <loc>{p['loc']}</loc>\n"
        xml += f"    <changefreq>{p['changefreq']}</changefreq>\n"
        xml += f"    <priority>{p['priority']}</priority>\n"
        xml += f"    <lastmod>{datetime.now().strftime('%Y-%m-%d')}</lastmod>\n"
        xml += f"  </url>\n"
    xml += "</urlset>"
    return Response(xml, mimetype="application/xml")


@app.route("/robots.txt")
def robots():
    content = f"""User-agent: *
Allow: /
Disallow: /api/
Disallow: /uploads/

Sitemap: https://{CUSTOM_DOMAIN}/sitemap.xml
"""
    return Response(content, mimetype="text/plain")


# ---------------------------------------------------------------------------
# Custom error handlers
# ---------------------------------------------------------------------------
@app.errorhandler(404)
def page_not_found(e):
    return render_template("404.html"), 404


@app.errorhandler(500)
def internal_error(e):
    return render_template("404.html", error_code=500), 500


# ---------------------------------------------------------------------------
# API: System
# ---------------------------------------------------------------------------
@app.route("/api/system/domain-info")
def domain_info():
    return jsonify({
        "ok": True,
        "custom_domain": CUSTOM_DOMAIN,
        "status": "connected",
        "verified": True,
        "ssl": "TLS 1.3 Active",
        "institution": "Dhole Patil College of Engineering, Pune"
    })


# ---------------------------------------------------------------------------
# API: Auth
# ---------------------------------------------------------------------------
@app.post("/api/register")
def register():
    data = request.get_json(silent=True) or {}
    required = ["name", "student_id", "room", "block", "floor", "branch", "contact", "email", "password"]
    if any(not str(data.get(k, "")).strip() for k in required):
        return jsonify({"ok": False, "message": "Please fill all required fields."}), 400

    if len(data["password"]) < 3:
        return jsonify({"ok": False, "message": "Password must contain at least 3 characters."}), 400

    photo_path = save_base64_image(data.get("photo"), data["student_id"].strip())
    if not photo_path:
        return jsonify({"ok": False, "message": "A clear registration photo is required."}), 400

    registration_photo = resolve_upload_path(photo_path)
    face_feature, face_error = extract_face_embedding(registration_photo)
    if face_feature is None:
        try:
            if registration_photo and os.path.isfile(registration_photo):
                os.remove(registration_photo)
        except OSError:
            pass
        return jsonify({
            "ok": False,
            "message": "Registration photo verification failed. " + face_error
        }), 400

    conn = db()
    try:
        conn.execute("""
            INSERT INTO students
            (student_id,name,room,block,floor,branch,contact,email,password_hash,photo_path,created_at)
            VALUES (?,?,?,?,?,?,?,?,?,?,?)
        """, (
            data["student_id"].strip(), data["name"].strip(), data["room"].strip(),
            data["block"].strip(), data["floor"].strip(), data["branch"].strip(),
            data["contact"].strip(), data["email"].strip(),
            generate_password_hash(data["password"]), photo_path,
            datetime.now().isoformat(timespec="seconds")
        ))
        conn.commit()
    except sqlite3.IntegrityError:
        conn.close()
        return jsonify({"ok": False, "message": "Student ID already registered."}), 409
    conn.close()
    return jsonify({"ok": True, "message": "Registration successful. You can now log in."})


@app.post("/api/login")
def login():
    data = request.get_json(silent=True) or {}
    role = str(data.get("role", "")).strip().lower()

    if role == "warden":
        username = str(data.get("username", "")).strip().lower()
        password = str(data.get("password", ""))
        if username == "warden" and password == "warden123":
            session.clear()
            session["role"] = "warden"
            return jsonify({"ok": True, "role": "warden"})
        return jsonify({"ok": False, "message": "Invalid warden credentials."}), 401

    if role in ("watchman", "security", "guard"):
        username = str(data.get("username", "")).strip().lower()
        password = str(data.get("password", ""))
        if username in ("watchman", "security", "guard") and password in ("watchman123", "guard123", "security123"):
            session.clear()
            session["role"] = "watchman"
            return jsonify({"ok": True, "role": "watchman"})
        return jsonify({"ok": False, "message": "Invalid security guard credentials."}), 401

    if role == "student":
        conn = db()
        row = conn.execute("SELECT * FROM students WHERE student_id=?", (data.get("student_id", "").strip(),)).fetchone()
        conn.close()
        if row and check_password_hash(row["password_hash"], data.get("password", "")):
            session.clear()
            session["role"] = "student"
            session["student_id"] = row["student_id"]
            return jsonify({"ok": True, "role": "student"})
        return jsonify({"ok": False, "message": "Invalid student ID or password."}), 401

    return jsonify({"ok": False, "message": "Select a valid login role."}), 400


@app.post("/api/logout")
def logout():
    session.clear()
    return jsonify({"ok": True})


@app.get("/api/me")
def me():
    if session.get("role") == "warden":
        return jsonify({"ok": True, "role": "warden", "username": "warden"})
    if session.get("role") == "watchman":
        return jsonify({"ok": True, "role": "watchman", "username": "Main Gate Security"})
    student = student_from_session()
    if student:
        return jsonify({
            "ok": True, "role": "student",
            "student": {
                "student_id": student["student_id"],
                "name": student["name"],
                "room": student["room"],
                "block": student["block"] if student["block"] else "",
                "floor": student["floor"] if student["floor"] else "",
                "branch": student["branch"],
                "contact": student["contact"],
                "email": student["email"],
                "photo_path": student["photo_path"]
            }
        })
    return jsonify({"ok": False}), 401


# ---------------------------------------------------------------------------
# API: Gatepasses
# ---------------------------------------------------------------------------
@app.post("/api/gatepass")
def create_gatepass():
    if not student_required():
        return jsonify({"ok": False, "message": "Student login required."}), 401

    data = request.get_json(silent=True) or {}
    try:
        days = int(data.get("days", 0))
    except ValueError:
        days = 0

    if not data.get("purpose") or not data.get("leave_date") or not data.get("leave_time") or days < 1:
        return jsonify({"ok": False, "message": "Enter purpose, date, time and valid number of days."}), 400

    try:
        leave = datetime.strptime(data["leave_date"], "%Y-%m-%d")
        return_date = leave + timedelta(days=days)
    except ValueError:
        return jsonify({"ok": False, "message": "Invalid leave date."}), 400

    gatepass_id = "GP-" + uuid.uuid4().hex[:10].upper()
    conn = db()
    conn.execute("""
        INSERT INTO gatepasses
        (gatepass_id,student_id,purpose,leave_date,leave_time,days,return_date,status,created_at)
        VALUES (?,?,?,?,?,?,?,?,?)
    """, (
        gatepass_id, session["student_id"], data["purpose"].strip(),
        data["leave_date"], data["leave_time"], days,
        return_date.strftime("%Y-%m-%d"), "Pending",
        datetime.now().isoformat(timespec="seconds")
    ))
    conn.commit()
    conn.close()
    return jsonify({"ok": True, "message": "Gatepass submitted.", "gatepass_id": gatepass_id})


@app.get("/api/student/gatepasses")
def student_gatepasses():
    if not student_required():
        return jsonify({"ok": False}), 401
    conn = db()
    rows = conn.execute("""
        SELECT g.*, s.name, s.room, s.branch, s.contact
        FROM gatepasses g
        JOIN students s ON s.student_id = g.student_id
        WHERE g.student_id=?
        ORDER BY g.id DESC
    """, (session["student_id"],)).fetchall()
    conn.close()
    return jsonify({"ok": True, "gatepasses": [dict(r) for r in rows]})


@app.get("/api/warden/students")
def warden_students():
    if not warden_required():
        return jsonify({"ok": False}), 403
    conn = db()
    rows = conn.execute("""
        SELECT student_id,name,room,block,floor,branch,contact,email,created_at FROM students
        ORDER BY name
    """).fetchall()
    conn.close()
    return jsonify({"ok": True, "students": [dict(r) for r in rows]})


@app.get("/api/warden/gatepasses")
def warden_gatepasses():
    if not warden_required():
        return jsonify({"ok": False}), 403
    conn = db()
    rows = conn.execute("""
        SELECT g.*, s.name, s.room, s.block, s.floor, s.branch, s.contact, s.email, s.photo_path
        FROM gatepasses g JOIN students s ON s.student_id=g.student_id
        ORDER BY g.id DESC
    """).fetchall()
    conn.close()
    return jsonify({"ok": True, "gatepasses": [dict(r) for r in rows]})


@app.post("/api/warden/gatepass/<gatepass_id>")
def update_gatepass(gatepass_id):
    if not warden_required():
        return jsonify({"ok": False}), 403
    data = request.get_json(silent=True) or {}
    status = data.get("status")
    if status not in ("Approved", "Rejected"):
        return jsonify({"ok": False, "message": "Invalid status."}), 400

    conn = db()
    conn.execute("""
        UPDATE gatepasses
        SET status=?, denial_reason=?, approved_at=?
        WHERE gatepass_id=?
    """, (
        status, data.get("reason") if status == "Rejected" else None,
        datetime.now().isoformat(timespec="seconds") if status == "Approved" else None,
        gatepass_id
    ))
    conn.commit()
    conn.close()
    return jsonify({"ok": True})


# ---------------------------------------------------------------------------
# API: Movements
# ---------------------------------------------------------------------------
@app.post("/api/movement")
def movement():
    if not student_required():
        return jsonify({"ok": False, "message": "Student login required."}), 401

    data = request.get_json(silent=True) or {}
    event_type = data.get("event_type")
    gatepass_id = data.get("gatepass_id")
    if event_type not in ("ENTRY", "EXIT") or not gatepass_id:
        return jsonify({"ok": False, "message": "Invalid movement request."}), 400

    # Never record a student movement unless their live face matches registration.
    verified, detail = verify_student_live_photo(session["student_id"], data.get("photo"))
    if not verified:
        return jsonify({"ok": False, "message": "Photo verification failed. " + detail}), 403

    conn = db()
    gp = conn.execute("""
        SELECT * FROM gatepasses WHERE gatepass_id=? AND student_id=? AND status='Approved'
    """, (gatepass_id, session["student_id"])).fetchone()
    if not gp:
        conn.close()
        return jsonify({"ok": False, "message": "Approved gatepass not found."}), 404

    conn.execute("""
        INSERT INTO movements
        (gatepass_id,student_id,event_type,event_time,latitude,longitude,photo_verified)
        VALUES (?,?,?,?,?,?,1)
    """, (
        gatepass_id, session["student_id"], event_type,
        datetime.now().isoformat(timespec="seconds"),
        data.get("latitude"), data.get("longitude")
    ))
    conn.commit()
    conn.close()
    return jsonify({
        "ok": True,
        "message": f"{event_type} recorded after face verification.",
        "photo_verified": True,
        "verification_detail": detail
    })


@app.get("/api/movements")
def movements():
    if not student_required() and not warden_required():
        return jsonify({"ok": False}), 401

    conn = db()
    if student_required():
        rows = conn.execute("""
            SELECT m.*, s.name, s.room
            FROM movements m JOIN students s ON s.student_id=m.student_id
            WHERE m.student_id=? ORDER BY m.id DESC
        """, (session["student_id"],)).fetchall()
    else:
        rows = conn.execute("""
            SELECT m.*, s.name, s.room
            FROM movements m JOIN students s ON s.student_id=m.student_id
            ORDER BY m.id DESC
        """).fetchall()
    conn.close()
    return jsonify({"ok": True, "movements": [dict(r) for r in rows]})


# ---------------------------------------------------------------------------
# API: Emergencies
# ---------------------------------------------------------------------------
@app.post("/api/emergency")
def emergency():
    if not student_required():
        return jsonify({"ok": False, "message": "Student login required."}), 401

    data = request.get_json(silent=True) or {}
    lat, lng = data.get("latitude"), data.get("longitude")
    message = data.get("message", "Student triggered an emergency alert.")
    conn = db()
    conn.execute("""
        INSERT INTO emergencies(student_id,message,latitude,longitude,created_at,status)
        VALUES (?,?,?,?,?,?)
    """, (
        session["student_id"], message, lat, lng,
        datetime.now().isoformat(timespec="seconds"), "NEW"
    ))
    conn.commit()
    conn.close()
    return jsonify({"ok": True, "message": "Emergency alert sent to the warden."})


@app.get("/api/emergencies")
def emergencies():
    if not warden_required():
        return jsonify({"ok": False}), 403
    conn = db()
    rows = conn.execute("""
        SELECT e.*, s.name, s.room, s.branch, s.contact
        FROM emergencies e JOIN students s ON s.student_id=e.student_id
        ORDER BY e.id DESC
    """).fetchall()
    conn.close()
    return jsonify({"ok": True, "emergencies": [dict(r) for r in rows]})


@app.post("/api/emergency/<int:emergency_id>/resolve")
def resolve_emergency(emergency_id):
    if not warden_required():
        return jsonify({"ok": False}), 403
    conn = db()
    conn.execute("UPDATE emergencies SET status='RESOLVED' WHERE id=?", (emergency_id,))
    conn.commit()
    conn.close()
    return jsonify({"ok": True})


# ---------------------------------------------------------------------------
# API: Stats
# ---------------------------------------------------------------------------
@app.get("/api/stats")
def stats():
    if not warden_required():
        return jsonify({"ok": False}), 403
    conn = db()
    students = conn.execute("SELECT COUNT(*) c FROM students").fetchone()["c"]
    total = conn.execute("SELECT COUNT(*) c FROM gatepasses").fetchone()["c"]
    pending = conn.execute("SELECT COUNT(*) c FROM gatepasses WHERE status='Pending'").fetchone()["c"]
    approved = conn.execute("SELECT COUNT(*) c FROM gatepasses WHERE status='Approved'").fetchone()["c"]
    rejected = conn.execute("SELECT COUNT(*) c FROM gatepasses WHERE status='Rejected'").fetchone()["c"]
    emergency_count = conn.execute("SELECT COUNT(*) c FROM emergencies WHERE status='NEW'").fetchone()["c"]
    conn.close()
    return jsonify({
        "ok": True, "students": students, "total": total,
        "pending": pending, "approved": approved, "rejected": rejected,
        "emergencies": emergency_count
    })


# ---------------------------------------------------------------------------
# API: Watchman / Security Guard
# ---------------------------------------------------------------------------
@app.post("/api/watchman/verify-pass")
def watchman_verify_pass():
    if not watchman_or_warden_required():
        return jsonify({"ok": False, "message": "Security authorization required."}), 403
    data = request.get_json(silent=True) or {}
    raw_input = str(data.get("pass_data", "")).strip()

    gatepass_id = raw_input
    if raw_input.startswith("{") or "gatepass_id" in raw_input:
        try:
            parsed = json.loads(raw_input)
            gatepass_id = parsed.get("gatepass_id", raw_input).strip()
        except Exception:
            match = re.search(r'["\']?gatepass_id["\']?\s*:\s*["\']([^"\']+)["\']', raw_input)
            if match:
                gatepass_id = match.group(1).strip()

    if not gatepass_id:
        return jsonify({"ok": False, "message": "No Gatepass ID or QR code data provided."}), 400

    conn = db()
    pass_row = conn.execute("""
        SELECT g.*, s.name, s.room, s.branch, s.contact, s.email, s.photo_path
        FROM gatepasses g
        JOIN students s ON g.student_id = s.student_id
        WHERE g.gatepass_id = ?
    """, (gatepass_id,)).fetchone()

    if not pass_row:
        pass_row = conn.execute("""
            SELECT g.*, s.name, s.room, s.branch, s.contact, s.email, s.photo_path
            FROM gatepasses g
            JOIN students s ON g.student_id = s.student_id
            WHERE g.student_id = ?
            ORDER BY g.id DESC LIMIT 1
        """, (gatepass_id,)).fetchone()

    if not pass_row:
        st = conn.execute("SELECT name, student_id FROM students WHERE student_id = ?", (gatepass_id,)).fetchone()
        conn.close()
        if st:
            return jsonify({
                "ok": False,
                "message": f"Student '{st['name']}' ({st['student_id']}) found, but no gatepass has been submitted yet."
            }), 404
        return jsonify({"ok": False, "message": f"Gatepass or Student ID '{gatepass_id}' was not found in registry."}), 404

    actual_gatepass_id = pass_row["gatepass_id"]

    movements_history = conn.execute("""
        SELECT event_type, event_time, remark, recorded_by, latitude, longitude
        FROM movements
        WHERE gatepass_id = ?
        ORDER BY id DESC
    """, (actual_gatepass_id,)).fetchall()

    conn.close()

    history_list = [dict(m) for m in movements_history]
    last_move = history_list[0] if history_list else None

    if not last_move:
        current_state = "IN_HOSTEL"
        state_label = "Inside Hostel (Not Yet Departed)"
    elif last_move["event_type"] in ("LEFT_HOSTEL", "EXIT"):
        current_state = "LEFT_HOSTEL"
        state_label = f"Left Hostel (Since {last_move['event_time']})"
    else:
        current_state = "REACHED_HOSTEL"
        state_label = f"Reached Hostel (Returned at {last_move['event_time']})"

    return jsonify({
        "ok": True,
        "gatepass": dict(pass_row),
        "history": history_list,
        "last_movement": last_move,
        "current_state": current_state,
        "state_label": state_label
    })


@app.post("/api/watchman/record-movement")
def watchman_record_movement():
    if not watchman_or_warden_required():
        return jsonify({"ok": False, "message": "Security authorization required."}), 403
    data = request.get_json(silent=True) or {}
    gatepass_id = str(data.get("gatepass_id", "")).strip()
    raw_event_type = str(data.get("event_type", "")).strip().upper()
    remark = str(data.get("remark", "")).strip() or "Security gate check verified"
    custom_time = str(data.get("event_time", "")).strip()
    lat = data.get("latitude")
    lng = data.get("longitude")

    if not gatepass_id:
        return jsonify({"ok": False, "message": "Gatepass ID required."}), 400

    if raw_event_type in ("LEFT_HOSTEL", "EXIT", "LEAVE", "DEPARTURE"):
        event_type = "LEFT_HOSTEL"
        display_action = "LEFT HOSTEL"
    elif raw_event_type in ("REACHED_HOSTEL", "ENTRY", "RETURN", "ARRIVAL"):
        event_type = "REACHED_HOSTEL"
        display_action = "REACHED HOSTEL"
    else:
        return jsonify({"ok": False, "message": "Select valid movement type (Left Hostel or Reached Hostel)."}), 400

    conn = db()
    gp = conn.execute(
        "SELECT student_id, status FROM gatepasses WHERE gatepass_id = ?", (gatepass_id,)
    ).fetchone()
    conn.close()
    if not gp:
        return jsonify({"ok": False, "message": "Gatepass not found."}), 404

    verified, detail = verify_student_live_photo(gp["student_id"], data.get("photo"))
    if not verified:
        return jsonify({"ok": False, "message": "Photo verification failed. " + detail}), 403

    event_time_str = custom_time if custom_time else datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    conn = db()
    conn.execute("""
        INSERT INTO movements (gatepass_id, student_id, event_type, event_time, latitude, longitude, photo_verified, remark, recorded_by)
        VALUES (?, ?, ?, ?, ?, ?, 1, ?, 'Main Gate Security')
    """, (gatepass_id, gp["student_id"], event_type, event_time_str, lat, lng, remark))
    conn.commit()
    conn.close()

    return jsonify({
        "ok": True,
        "message": f"Successfully logged '{display_action}' for {gp['student_id']} ({gatepass_id}) at {event_time_str} after face verification.",
        "event_type": event_type,
        "event_time": event_time_str,
        "remark": remark,
        "gatepass_id": gatepass_id,
        "photo_verified": True,
        "verification_detail": detail
    })


@app.get("/api/watchman/logs")
def watchman_logs():
    if not watchman_or_warden_required():
        return jsonify({"ok": False}), 403
    conn = db()
    rows = conn.execute("""
        SELECT m.*, s.name, s.room, s.contact, s.branch, s.photo_path
        FROM movements m
        JOIN students s ON m.student_id = s.student_id
        ORDER BY m.id DESC LIMIT 100
    """).fetchall()
    conn.close()
    return jsonify({"ok": True, "movements": [dict(r) for r in rows]})


@app.get("/api/watchman/emergencies")
def watchman_emergencies():
    if not watchman_or_warden_required():
        return jsonify({"ok": False}), 403
    conn = db()
    rows = conn.execute("""
        SELECT e.*, s.name, s.room, s.contact, s.branch, s.photo_path
        FROM emergencies e
        JOIN students s ON e.student_id = s.student_id
        ORDER BY CASE WHEN e.status='NEW' THEN 0 WHEN e.status='PATROL DISPATCHED' THEN 1 ELSE 2 END, e.id DESC
    """).fetchall()
    conn.close()
    return jsonify({"ok": True, "emergencies": [dict(r) for r in rows]})


@app.post("/api/watchman/emergency/<int:emergency_id>/status")
def watchman_emergency_status(emergency_id):
    if not watchman_or_warden_required():
        return jsonify({"ok": False}), 403
    data = request.get_json(silent=True) or {}
    new_status = data.get("status", "PATROL DISPATCHED")
    conn = db()
    conn.execute("UPDATE emergencies SET status=? WHERE id=?", (new_status, emergency_id))
    conn.commit()
    conn.close()
    return jsonify({"ok": True, "message": f"Emergency alert status updated to '{new_status}'."})


@app.get("/api/watchman/stats")
def watchman_stats():
    if not watchman_or_warden_required():
        return jsonify({"ok": False}), 403
    today_prefix = datetime.now().strftime("%Y-%m-%d")
    conn = db()
    today_movements = conn.execute("SELECT COUNT(*) c FROM movements WHERE event_time LIKE ?", (today_prefix + "%",)).fetchone()["c"]
    left_today = conn.execute("SELECT COUNT(*) c FROM movements WHERE (event_type='LEFT_HOSTEL' OR event_type='EXIT') AND event_time LIKE ?", (today_prefix + "%",)).fetchone()["c"]
    reached_today = conn.execute("SELECT COUNT(*) c FROM movements WHERE (event_type='REACHED_HOSTEL' OR event_type='ENTRY') AND event_time LIKE ?", (today_prefix + "%",)).fetchone()["c"]
    active_emergencies = conn.execute("SELECT COUNT(*) c FROM emergencies WHERE status != 'RESOLVED'").fetchone()["c"]
    conn.close()
    return jsonify({
        "ok": True,
        "today_movements": today_movements,
        "left_today": left_today,
        "reached_today": reached_today,
        "active_emergencies": active_emergencies
    })


# ---------------------------------------------------------------------------
# API: Contact form
# ---------------------------------------------------------------------------
@app.post("/api/contact")
def contact():
    data = request.get_json(silent=True) or {}
    name = str(data.get("name", "")).strip()
    email = str(data.get("email", "")).strip()
    subject = str(data.get("subject", "General Enquiry")).strip()
    message = str(data.get("message", "")).strip()

    if not name or not email or not message:
        return jsonify({"ok": False, "message": "Please fill all required fields."}), 400

    if MAIL_AVAILABLE and mail and CONTACT_RECIPIENT:
        try:
            msg = MailMessage(
                subject=f"[DPCOE Gatepass Portal] {subject}",
                recipients=[CONTACT_RECIPIENT],
                body=f"From: {name} <{email}>\n\nMessage:\n{message}",
                reply_to=email
            )
            mail.send(msg)
        except Exception as ex:
            app.logger.error(f"Failed to send contact email: {ex}")

    return jsonify({"ok": True, "message": "Your message has been received. The hostel administration will contact you shortly."})


# ---------------------------------------------------------------------------
# API: Forgot / Reset Password
# ---------------------------------------------------------------------------
@app.post("/api/forgot-password")
def forgot_password():
    data = request.get_json(silent=True) or {}
    student_id = str(data.get("student_id", "")).strip()
    email = str(data.get("email", "")).strip().lower()

    if not student_id or not email:
        return jsonify({"ok": False, "message": "Please enter your Student ID and registered email."}), 400

    conn = db()
    student = conn.execute(
        "SELECT student_id, email, name FROM students WHERE student_id = ?",
        (student_id,)
    ).fetchone()

    # Always return a generic response to prevent user enumeration
    if not student or student["email"].lower() != email:
        conn.close()
        return jsonify({
            "ok": True,
            "email_sent": False,
            "message": "If that Student ID and email match our records, a reset code has been sent."
        })

    # Invalidate any existing unused tokens for this student
    conn.execute(
        "UPDATE password_resets SET used = 1 WHERE student_id = ? AND used = 0",
        (student_id,)
    )

    # Generate a secure 8-char uppercase token (32 bits of entropy)
    token = uuid.uuid4().hex[:8].upper()
    expires_at = (datetime.now() + timedelta(minutes=30)).isoformat(timespec="seconds")

    conn.execute(
        "INSERT INTO password_resets (student_id, token, created_at, expires_at, used) VALUES (?,?,?,?,0)",
        (student_id, token, datetime.now().isoformat(timespec="seconds"), expires_at)
    )
    conn.commit()
    conn.close()

    email_sent = False
    # Attempt to send via Flask-Mail if configured
    if MAIL_AVAILABLE and mail and app.config.get("MAIL_USERNAME"):
        try:
            msg = MailMessage(
                subject="[DPCOE Gatepass Portal] Password Reset Code",
                recipients=[email],
                body=(
                    f"Dear {student['name']},\n\n"
                    f"Your password reset code for the DPCOE Hostel Gatepass Portal is:\n\n"
                    f"    {token}\n\n"
                    f"This code is valid for 30 minutes. Do not share it with anyone.\n\n"
                    f"If you did not request this, please ignore this email.\n\n"
                    f"— DPCOE Hostel Administration"
                )
            )
            mail.send(msg)
            email_sent = True
        except Exception as ex:
            app.logger.error(f"Failed to send reset email: {ex}")

    return jsonify({
        "ok": True,
        "email_sent": email_sent,
        # Only return token in response when email is NOT configured (demo/dev mode)
        "token": token if not email_sent else None,
        "message": (
            f"Reset code sent to {email}. Please check your inbox."
            if email_sent
            else "Reset code generated. Copy it from the screen below."
        )
    })


@app.post("/api/reset-password")
def reset_password():
    data = request.get_json(silent=True) or {}
    token = str(data.get("token", "")).strip().upper()
    new_password = str(data.get("new_password", "")).strip()

    if not token or not new_password:
        return jsonify({"ok": False, "message": "Reset code and new password are required."}), 400

    if len(new_password) < 6:
        return jsonify({"ok": False, "message": "Password must be at least 6 characters long."}), 400

    conn = db()
    reset_row = conn.execute(
        "SELECT * FROM password_resets WHERE token = ? AND used = 0",
        (token,)
    ).fetchone()

    if not reset_row:
        conn.close()
        return jsonify({"ok": False, "message": "Invalid or already used reset code. Please request a new one."}), 400

    # Check expiry
    try:
        expires_at = datetime.fromisoformat(reset_row["expires_at"])
        if datetime.now() > expires_at:
            conn.execute("UPDATE password_resets SET used = 1 WHERE token = ?", (token,))
            conn.commit()
            conn.close()
            return jsonify({"ok": False, "message": "This reset code has expired. Please request a new one."}), 400
    except Exception:
        pass

    # Update the password and mark token as used
    new_hash = generate_password_hash(new_password)
    conn.execute(
        "UPDATE students SET password_hash = ? WHERE student_id = ?",
        (new_hash, reset_row["student_id"])
    )
    conn.execute("UPDATE password_resets SET used = 1 WHERE token = ?", (token,))
    conn.commit()
    conn.close()

    return jsonify({"ok": True, "message": "Password reset successfully! You can now log in with your new password."})


# ---------------------------------------------------------------------------
# API: Hostel Complaints (merged from HostelCare)
# ---------------------------------------------------------------------------

def init_complaints_db():
    """Add complaints table to the existing hostel.db (safe migration)."""
    conn = db()
    conn.executescript("""
    CREATE TABLE IF NOT EXISTS complaints (
        id           INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id   TEXT NOT NULL,
        student_name TEXT NOT NULL,
        room         TEXT NOT NULL,
        title        TEXT NOT NULL,
        description  TEXT NOT NULL,
        category     TEXT DEFAULT 'Other',
        priority     TEXT DEFAULT 'Low',
        status       TEXT DEFAULT 'Pending',
        created_at   TEXT NOT NULL,
        FOREIGN KEY(student_id) REFERENCES students(student_id) ON DELETE CASCADE
    );
    """)
    conn.commit()
    conn.close()


@app.get("/api/complaints")
def get_complaints():
    role = session.get("role")
    if role not in ("student", "warden"):
        return jsonify({"ok": False}), 401

    conn = db()
    if role == "student":
        sid = session.get("student_id")
        rows = conn.execute(
            "SELECT * FROM complaints WHERE student_id=? ORDER BY id DESC", (sid,)
        ).fetchall()
    else:
        rows = conn.execute(
            "SELECT * FROM complaints ORDER BY id DESC"
        ).fetchall()
    conn.close()
    return jsonify({"ok": True, "complaints": [dict(r) for r in rows]})


@app.post("/api/complaints")
def create_complaint():
    if not student_required():
        return jsonify({"ok": False, "message": "Student login required."}), 401

    data = request.get_json(silent=True) or {}
    title       = str(data.get("title", "")).strip()
    description = str(data.get("description", "")).strip()
    room        = str(data.get("room", "")).strip()
    category    = str(data.get("category", "Other")).strip()
    priority    = str(data.get("priority", "Low")).strip()

    if not title or not description or not room:
        return jsonify({"ok": False, "message": "Title, description and room are required."}), 400

    conn = db()
    student = conn.execute(
        "SELECT name, room FROM students WHERE student_id=?", (session["student_id"],)
    ).fetchone()
    if not student:
        conn.close()
        return jsonify({"ok": False, "message": "Student not found."}), 404

    effective_room = room if room else student["room"]

    conn.execute("""
        INSERT INTO complaints (student_id, student_name, room, title, description, category, priority, status, created_at)
        VALUES (?,?,?,?,?,?,?,'Pending',?)
    """, (
        session["student_id"], student["name"], effective_room,
        title, description, category, priority,
        datetime.now().isoformat(timespec="seconds")
    ))
    conn.commit()
    conn.close()
    return jsonify({"ok": True, "message": "Complaint submitted successfully."})


@app.patch("/api/complaints/<int:complaint_id>")
def update_complaint(complaint_id):
    if not warden_required():
        return jsonify({"ok": False}), 403

    data   = request.get_json(silent=True) or {}
    status = data.get("status", "")
    if status not in ("Pending", "In Progress", "Resolved"):
        return jsonify({"ok": False, "message": "Invalid status."}), 400

    conn = db()
    conn.execute("UPDATE complaints SET status=? WHERE id=?", (status, complaint_id))
    conn.commit()
    conn.close()
    return jsonify({"ok": True})


@app.get("/api/complaints/stats")
def complaint_stats():
    if session.get("role") not in ("student", "warden"):
        return jsonify({"ok": False}), 401

    conn = db()
    if session.get("role") == "student":
        sid = session.get("student_id")
        total      = conn.execute("SELECT COUNT(*) c FROM complaints WHERE student_id=?", (sid,)).fetchone()["c"]
        pending    = conn.execute("SELECT COUNT(*) c FROM complaints WHERE student_id=? AND status='Pending'", (sid,)).fetchone()["c"]
        inprogress = conn.execute("SELECT COUNT(*) c FROM complaints WHERE student_id=? AND status='In Progress'", (sid,)).fetchone()["c"]
        resolved   = conn.execute("SELECT COUNT(*) c FROM complaints WHERE student_id=? AND status='Resolved'", (sid,)).fetchone()["c"]
    else:
        total      = conn.execute("SELECT COUNT(*) c FROM complaints").fetchone()["c"]
        pending    = conn.execute("SELECT COUNT(*) c FROM complaints WHERE status='Pending'").fetchone()["c"]
        inprogress = conn.execute("SELECT COUNT(*) c FROM complaints WHERE status='In Progress'").fetchone()["c"]
        resolved   = conn.execute("SELECT COUNT(*) c FROM complaints WHERE status='Resolved'").fetchone()["c"]
    conn.close()
    return jsonify({"ok": True, "total": total, "pending": pending, "inprogress": inprogress, "resolved": resolved})


# ---------------------------------------------------------------------------
# API: All Records (Warden only - persistent view of all data)
# ---------------------------------------------------------------------------
@app.get("/api/warden/all-records")
def warden_all_records():
    """Return all registered students and all movement records for the warden dashboard."""
    if not warden_required():
        return jsonify({"ok": False}), 403

    conn = db()

    # All students
    students = conn.execute("""
        SELECT student_id, name, room, block, floor, branch, contact, email, created_at, photo_path
        FROM students ORDER BY created_at DESC
    """).fetchall()

    # All movements with student details
    movements = conn.execute("""
        SELECT m.id, m.gatepass_id, m.student_id, m.event_type, m.event_time,
               m.latitude, m.longitude, m.photo_verified, m.remark, m.recorded_by,
               s.name, s.room, s.branch, s.contact
        FROM movements m
        JOIN students s ON m.student_id = s.student_id
        ORDER BY m.id DESC
    """).fetchall()

    # All gatepasses with student info
    gatepasses = conn.execute("""
        SELECT g.gatepass_id, g.student_id, g.purpose, g.leave_date, g.leave_time,
               g.days, g.return_date, g.status, g.denial_reason, g.created_at,
               g.approved_at, s.name, s.room, s.branch, s.block, s.floor
        FROM gatepasses g
        JOIN students s ON g.student_id = s.student_id
        ORDER BY g.id DESC
    """).fetchall()

    conn.close()

    return jsonify({
        "ok": True,
        "students": [dict(r) for r in students],
        "movements": [dict(r) for r in movements],
        "gatepasses": [dict(r) for r in gatepasses],
        "summary": {
            "total_students": len(students),
            "total_movements": len(movements),
            "total_gatepasses": len(gatepasses),
        }
    })

# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------
init_db()
init_complaints_db()

if __name__ == "__main__":
    port = int(os.environ.get("PORT", 5000))
    app.run(debug=True, host="0.0.0.0", port=port)

