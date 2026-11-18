# DPCOE HostelCare — Hostel Complaint System

A sub-module of the **DPCOE Gatepass Project** for managing hostel complaints with AI-powered categorization.

## Folder Structure

```
hostel_complaint/
├── index.html          ← Frontend (DPCOE Gatepass styled)
├── style.css           ← Stylesheet (Inter font · Navy #1e3a8a palette)
├── app.js              ← Frontend logic (AI detection + API calls)
└── backend/
    ├── server.js       ← Express API server (port 3001)
    ├── package.json
    ├── package-lock.json
    ├── node_modules/   ← Already included
    └── hostelcare.db   ← SQLite database (auto-created on first run)
```

## How to Run

1. Open a terminal in the `backend/` folder:
   ```
   cd "DPCOE Gatepass\hostel_complaint\backend"
   node server.js
   ```

2. Open your browser at: **http://localhost:3001**

## Demo Credentials

| Role    | Email                 | Password  |
|---------|-----------------------|-----------|
| Student | any email             | any password (auto-registered) |
| Admin   | admin@hostel.com      | admin123  |

## Features

- 🤖 **AI Auto-Categorization** — detects Electrical, Plumbing, Wi-Fi, Cleaning, Food, Security, Furniture
- 🚨 **AI Priority Detection** — High / Medium / Low based on complaint keywords
- 📊 **Student Dashboard** — submit & track your own complaints
- 👨‍💼 **Admin Dashboard** — view all complaints, update statuses
- 🔍 **Filters** — search by text, filter by status and priority
- 💡 **AI Insights** — resolution rate, top category, most affected area

## Notes

- The backend runs on **port 3001** (separate from DPCOE Gatepass which uses port 5000)
- Design matches DPCOE Gatepass Portal (Inter font, Oxford Navy `#1e3a8a`, institutional aesthetic)
- Database (`hostelcare.db`) is auto-created inside `backend/` on first run
