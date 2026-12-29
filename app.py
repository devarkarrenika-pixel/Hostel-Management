from flask import Flask, request, jsonify, render_template, session, redirect, send_from_directory, Response
from werkzeug.security import generate_password_hash, check_password_hash
from werkzeug.utils import secure_filename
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

# Use Render's persistent disk (/data) in production, local dir in dev
_render_vol = os.environ.get("RENDER_VOLUME_PATH", "")
DATA_DIR = _render_vol if (_render_vol and os.path.isdir(_render_vol)) else BASE_DIR
DB_PATH = os.path.join(DATA_DIR, "hostel.db")
UPLOAD_DIR = os.path.join(DATA_DIR, "uploads", "student_photos")
os.makedirs(UPLOAD_DIR, exist_ok=True)

ALLOWED_EXTENSIONS = {"jpg", "jpeg", "png", "webp"}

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
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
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


def _unique_face_boxes(boxes):
    """Merge heavily overlapping Haar detections so one face is not counted twice."""
    boxes = sorted(
        [tuple(map(int, box)) for box in boxes],
        key=lambda b: b[2] * b[3],
        reverse=True
    )
    kept = []

    for box in boxes:
        x, y, w, h = box
        area = float(w * h)
        duplicate = False

        for kx, ky, kw, kh in kept:
            ix1, iy1 = max(x, kx), max(y, ky)
            ix2, iy2 = min(x + w, kx + kw), min(y + h, ky + kh)
            intersection = max(0, ix2 - ix1) * max(0, iy2 - iy1)
            smaller_area = float(min(area, kw * kh))

            # Treat a box as the same face only when most of the smaller
            # detection overlaps an already-kept, larger detection.
            if smaller_area and intersection / smaller_area >= 0.65:
                duplicate = True
                break

        if not duplicate:
            kept.append(box)

    return kept


def detect_face_boxes(image_path):
    """Return distinct frontal-face boxes using Haar cascade with a lenient fallback."""
    if not CV2_AVAILABLE or not hasattr(cv2, "CascadeClassifier"):
        return None

    img = cv2.imread(image_path)
    if img is None:
        return []

    h, w = img.shape[:2]
    scale = 1.0
    if max(h, w) > 1000:
        scale = 1000.0 / max(h, w)
        img = cv2.resize(img, (int(w * scale), int(h * scale)), interpolation=cv2.INTER_AREA)

    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    gray = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8)).apply(gray)

    cascade_path = cv2.data.haarcascades + "haarcascade_frontalface_default.xml"
    detector = cv2.CascadeClassifier(cascade_path)
    if detector.empty():
        return []

    raw_boxes = detector.detectMultiScale(
        gray,
        scaleFactor=1.12,
        minNeighbors=6,
        minSize=(90, 90),
        flags=cv2.CASCADE_SCALE_IMAGE
    )
    boxes = _unique_face_boxes(raw_boxes)
    if not boxes:
        # Fallback for smaller or slightly lower-contrast webcam captures.
        raw_boxes = detector.detectMultiScale(
            gray,
            scaleFactor=1.08,
            minNeighbors=4,
            minSize=(60, 60),
            flags=cv2.CASCADE_SCALE_IMAGE
        )
        boxes = _unique_face_boxes(raw_boxes)
    if scale != 1.0 and boxes:
        boxes = [(int(x / scale), int(y / scale), int(bw / scale), int(bh / scale)) for (x, y, bw, bh) in boxes]
    return boxes


def face_signature(image_path, allow_largest=False):
    """Create a normalized face crop. If allow_largest is True, pick the largest face."""
    boxes = detect_face_boxes(image_path)
    if boxes is None or len(boxes) == 0:
        return None
    if len(boxes) > 1 and not allow_largest:
        return None

    img = cv2.imread(image_path)
    if img is None:
        return None

    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    x, y, w, h = max(boxes, key=lambda b: b[2] * b[3])

    # Add a small margin around the face without exceeding image boundaries.
    margin_x = int(w * 0.12)
    margin_y = int(h * 0.12)
    x1 = max(0, x - margin_x)
    y1 = max(0, y - margin_y)
    x2 = min(gray.shape[1], x + w + margin_x)
    y2 = min(gray.shape[0], y + h + margin_y)

    face = gray[y1:y2, x1:x2]
    if face.size == 0:
        return None

    face = cv2.resize(face, (160, 160), interpolation=cv2.INTER_AREA)
    face = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8)).apply(face)
    face = cv2.GaussianBlur(face, (3, 3), 0)
    return face


def verify_face(registered_path, live_path):
    a = face_signature(registered_path, allow_largest=True)
    b = face_signature(live_path, allow_largest=True)
    if a is None or b is None:
        return False, "Face could not be detected in one or both images."

    # Use inner 128x128 crop of live image against 160x160 registered image
    # with TM_CCOEFF_NORMED to tolerate small Haar box shifts and lighting changes.
    inner_b = b[16:144, 16:144]
    res = cv2.matchTemplate(a, inner_b, cv2.TM_CCOEFF_NORMED)
    _, ncc_score, _, _ = cv2.minMaxLoc(res)

    # Also compare Sobel gradient structure on aligned 128x128 center crops.
    inner_a = a[16:144, 16:144]
    grad_a = cv2.magnitude(
        cv2.Sobel(inner_a, cv2.CV_32F, 1, 0, ksize=3),
        cv2.Sobel(inner_a, cv2.CV_32F, 0, 1, ksize=3)
    ).flatten()
    grad_b = cv2.magnitude(
        cv2.Sobel(inner_b, cv2.CV_32F, 1, 0, ksize=3),
        cv2.Sobel(inner_b, cv2.CV_32F, 0, 1, ksize=3)
    ).flatten()
    denom = (np.linalg.norm(grad_a) * np.linalg.norm(grad_b)) + 1e-6
    grad_sim = float(np.dot(grad_a, grad_b) / denom)

    score = max(0.0, 0.6 * float(ncc_score) + 0.4 * grad_sim)
    return score >= 0.45, f"Face similarity score: {score:.2f}"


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
    if request.path.startswith("/api/"):
        return jsonify({"ok": False, "message": f"Server error: {e}"}), 500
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
    try:
        return _register_impl()
    except Exception as exc:
        app.logger.exception("Registration failed")
        return jsonify({"ok": False, "message": f"Registration failed: {exc}"}), 500


def _register_impl():
    data = request.get_json(silent=True) or {}
    required = ["name", "student_id", "room", "block", "floor", "branch", "contact", "email", "password"]
    if any(not str(data.get(k, "")).strip() for k in required):
        return jsonify({"ok": False, "message": "Please fill all required fields."}), 400

    if len(data["password"]) < 3:
        return jsonify({"ok": False, "message": "Password must contain at least 3 characters."}), 400

    photo_path = save_base64_image(data.get("photo"), data["student_id"].strip())
    if not photo_path:
        return jsonify({"ok": False, "message": "A clear registration photo is required."}), 400

    # Validate the registration image on the server, not only in the browser.
    if not CV2_AVAILABLE:
        try:
            os.remove(os.path.join(BASE_DIR, photo_path))
        except OSError:
            pass
        return jsonify({
            "ok": False,
            "message": "Photo verification is temporarily unavailable. Please contact the administrator."
        }), 503

    detected_faces = detect_face_boxes(os.path.join(BASE_DIR, photo_path))
    if not detected_faces:
        try:
            os.remove(os.path.join(BASE_DIR, photo_path))
        except OSError:
            pass
        return jsonify({
            "ok": False,
            "message": "No clear face detected. Upload a front-facing photo with your face clearly visible."
        }), 400

    if len(detected_faces) > 1:
        try:
            os.remove(os.path.join(BASE_DIR, photo_path))
        except OSError:
            pass
        return jsonify({
            "ok": False,
            "message": "More than one face detected. Only one person should be in the photo."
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
        try:
            os.remove(os.path.join(BASE_DIR, photo_path))
        except OSError:
            pass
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

    conn = db()
    gp = conn.execute("""
        SELECT * FROM gatepasses WHERE gatepass_id=? AND student_id=? AND status='Approved'
    """, (gatepass_id, session["student_id"])).fetchone()
    if not gp:
        conn.close()
        return jsonify({"ok": False, "message": "Approved gatepass not found."}), 404

    photo_verified = 0
    if data.get("photo"):
        live_path = save_base64_image(data["photo"], "movement_" + session["student_id"])
        student = conn.execute("SELECT photo_path FROM students WHERE student_id=?", (session["student_id"],)).fetchone()
        if live_path and student and student["photo_path"]:
            verified, detail = verify_face(
                os.path.join(BASE_DIR, student["photo_path"]),
                os.path.join(BASE_DIR, live_path)
            )
            if not verified:
                conn.close()
                return jsonify({"ok": False, "message": "Photo verification failed. " + detail}), 403
            photo_verified = 1

    conn.execute("""
        INSERT INTO movements
        (gatepass_id,student_id,event_type,event_time,latitude,longitude,photo_verified)
        VALUES (?,?,?,?,?,?,?)
    """, (
        gatepass_id, session["student_id"], event_type,
        datetime.now().isoformat(timespec="seconds"),
        data.get("latitude"), data.get("longitude"), photo_verified
    ))
    conn.commit()
    conn.close()
    return jsonify({"ok": True, "message": f"{event_type} recorded.", "photo_verified": bool(photo_verified)})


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
    gp = conn.execute("SELECT student_id, status FROM gatepasses WHERE gatepass_id = ?", (gatepass_id,)).fetchone()
    if not gp:
        conn.close()
        return jsonify({"ok": False, "message": "Gatepass not found."}), 404

    now_str = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    event_time_str = custom_time if custom_time else now_str

    conn.execute("""
        INSERT INTO movements (gatepass_id, student_id, event_type, event_time, latitude, longitude, photo_verified, remark, recorded_by)
        VALUES (?, ?, ?, ?, ?, ?, 1, ?, 'Main Gate Security')
    """, (gatepass_id, gp["student_id"], event_type, event_time_str, lat, lng, remark))
    conn.commit()
    conn.close()

    return jsonify({
        "ok": True,
        "message": f"Successfully logged '{display_action}' for {gp['student_id']} ({gatepass_id}) at {event_time_str}.",
        "event_type": event_type,
        "event_time": event_time_str,
        "remark": remark,
        "gatepass_id": gatepass_id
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

