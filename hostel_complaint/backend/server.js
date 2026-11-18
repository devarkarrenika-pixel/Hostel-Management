const express = require("express");
const cors = require("cors");
const path = require("path");
const Database = require("better-sqlite3");
const bcrypt = require("bcryptjs");

const app = express();
app.use(cors());
app.use(express.json());

/* ---------- SERVE THE WEBSITE (index.html, style.css, app.js) ---------- */
const siteFolder = path.join(__dirname, "..");   // hostel_complaint folder
app.use(express.static(siteFolder));
app.get("/", (req, res) => res.sendFile(path.join(siteFolder, "index.html")));

/* ---------- DATABASE ---------- */
const db = new Database(path.join(__dirname, "hostelcare.db"));

db.exec(`
CREATE TABLE IF NOT EXISTS users (
  email    TEXT PRIMARY KEY,
  name     TEXT NOT NULL,
  password TEXT NOT NULL,
  role     TEXT NOT NULL CHECK (role IN ('student','admin'))
);

CREATE TABLE IF NOT EXISTS complaints (
  id           INTEGER PRIMARY KEY AUTOINCREMENT,
  studentName  TEXT NOT NULL,
  studentEmail TEXT NOT NULL,
  room         TEXT NOT NULL,
  title        TEXT NOT NULL,
  description  TEXT NOT NULL,
  category     TEXT,
  priority     TEXT,
  status       TEXT DEFAULT 'Pending',
  date         TEXT,
  FOREIGN KEY (studentEmail) REFERENCES users(email)
);
`);

/* ---------- SEED ADMIN (runs once) ---------- */
if (!db.prepare("SELECT 1 FROM users WHERE email = ?").get("admin@hostel.com")) {
  db.prepare("INSERT INTO users VALUES (?,?,?,?)")
    .run("admin@hostel.com", "Admin", bcrypt.hashSync("admin123", 10), "admin");
}

/* ---------- LOGIN ---------- */
app.post("/api/login", (req, res) => {
  const { email, password, role } = req.body;

  if (!email || !password) {
    return res.status(400).json({ error: "Email and password required" });
  }

  let user = db.prepare("SELECT * FROM users WHERE email = ?").get(email);

  if (!user) {
    if (role !== "student") {
      return res.status(401).json({ error: "Invalid admin credentials" });
    }
    const name = email.split("@")[0];
    db.prepare("INSERT INTO users VALUES (?,?,?,?)")
      .run(email, name, bcrypt.hashSync(password, 10), "student");
    user = { email, name, role: "student" };
  } else {
    if (!bcrypt.compareSync(password, user.password)) {
      return res.status(401).json({ error: "Wrong password" });
    }
    if (user.role !== role) {
      return res.status(403).json({ error: `This account is a ${user.role} account` });
    }
  }

  res.json({ email: user.email, name: user.name, role: user.role });
});

/* ---------- GET COMPLAINTS ---------- */
app.get("/api/complaints", (req, res) => {
  const { email, role } = req.query;

  const rows = role === "admin"
    ? db.prepare("SELECT * FROM complaints ORDER BY id DESC").all()
    : db.prepare("SELECT * FROM complaints WHERE studentEmail = ? ORDER BY id DESC").all(email || "");

  res.json(rows);
});

/* ---------- ADD COMPLAINT ---------- */
app.post("/api/complaints", (req, res) => {
  const c = req.body;

  if (!c.studentEmail || !c.studentName || !c.room || !c.title || !c.description) {
    return res.status(400).json({ error: "Missing fields" });
  }

  const owner = db.prepare("SELECT 1 FROM users WHERE email = ?").get(c.studentEmail);
  if (!owner) {
    return res.status(401).json({ error: "Unknown user. Please log out and log in again." });
  }

  const date = new Date().toLocaleDateString("en-IN");

  const info = db.prepare(`
    INSERT INTO complaints
    (studentName, studentEmail, room, title, description, category, priority, status, date)
    VALUES (?,?,?,?,?,?,?,'Pending',?)
  `).run(c.studentName, c.studentEmail, c.room, c.title, c.description, c.category, c.priority, date);

  res.json({ id: info.lastInsertRowid });
});

/* ---------- UPDATE STATUS ---------- */
app.patch("/api/complaints/:id", (req, res) => {
  const { status } = req.body;

  if (!["Pending", "In Progress", "Resolved"].includes(status)) {
    return res.status(400).json({ error: "Invalid status" });
  }

  db.prepare("UPDATE complaints SET status = ? WHERE id = ?").run(status, req.params.id);
  res.json({ ok: true });
});

const PORT = 3001;
app.listen(PORT, () => {
  console.log("HostelCare Complaint System is running.");
  console.log("Open the website at: http://localhost:" + PORT);
});
