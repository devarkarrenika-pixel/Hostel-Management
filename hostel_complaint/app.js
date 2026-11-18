/* =====================================================
   DPCOE HOSTELCARE — Complaint Management System
   AI-powered · Connected to Node.js + SQLite backend
   ===================================================== */


/* ================= CONFIG ================= */

const API = "http://localhost:3001/api";


/* ================= DATA ================= */

let complaints = [];


/* ================= CURRENT USER ================= */

let currentUser = JSON.parse(
    localStorage.getItem("hostelCurrentUser") || "null"
);


/* ================= HELPERS ================= */

const $ = (id) => document.getElementById(id);


/* ================= LOAD FROM DATABASE ================= */

async function loadComplaints() {

    if (!currentUser) return;

    try {

        const res = await fetch(
            `${API}/complaints?email=${encodeURIComponent(currentUser.email)}&role=${currentUser.role}`
        );

        complaints = await res.json();

    } catch (err) {

        complaints = [];

        showToast("Cannot reach server. Is the backend running?");

    }

    updateDashboard();

    renderComplaints();

    updateInsights(getVisibleComplaints());

}


/* ================= TOAST ================= */

function showToast(message) {

    const toast = $("toast");

    toast.textContent = message;

    toast.classList.add("show");

    setTimeout(() => {

        toast.classList.remove("show");

    }, 2500);

}


/* =====================================================
   AI CATEGORY DETECTION
   ===================================================== */

function detectCategory(text) {

    const input = text.toLowerCase();

    const has = (words) => words.some(w => input.includes(w));

    if (has(["light", "bulb", "fan", "switch", "electric",
             "electricity", "socket", "power", "ac", "plug"])) {
        return "Electrical";
    }

    if (has(["water", "tap", "pipe", "leak", "toilet",
             "bathroom", "flush", "drain", "shower"])) {
        return "Plumbing";
    }

    if (has(["wifi", "wi-fi", "internet", "network",
             "router", "connection"])) {
        return "Internet / Wi-Fi";
    }

    if (has(["dirty", "clean", "garbage", "trash",
             "dust", "smell", "waste"])) {
        return "Cleaning";
    }

    if (has(["food", "mess", "canteen", "breakfast",
             "lunch", "dinner", "meal"])) {
        return "Food / Mess";
    }

    if (has(["security", "theft", "stolen", "lock",
             "door", "stranger", "unsafe"])) {
        return "Security";
    }

    if (has(["bed", "chair", "table", "desk",
             "mattress", "cupboard", "furniture"])) {
        return "Furniture";
    }

    return "Other";

}


/* =====================================================
   AI PRIORITY DETECTION
   ===================================================== */

function detectPriority(text) {

    const input = text.toLowerCase();

    const highWords = [
        "fire", "smoke", "emergency", "danger", "dangerous",
        "shock", "electric shock", "gas leak", "flood", "flooding",
        "theft", "stolen", "unsafe", "injury", "injured",
        "broken door", "no water", "water flooding"
    ];

    for (const word of highWords) {
        if (input.includes(word)) return "High";
    }

    const mediumWords = [
        "not working", "broken", "leaking", "slow", "problem",
        "issue", "dirty", "noise", "wifi", "internet", "fan", "light"
    ];

    for (const word of mediumWords) {
        if (input.includes(word)) return "Medium";
    }

    return "Low";

}


/* =====================================================
   STATUS / PRIORITY BADGE CLASSES
   ===================================================== */

function getStatusClass(status) {
    if (status === "Pending")     return "badge-pending";
    if (status === "In Progress") return "badge-progress";
    return "badge-resolved";
}

function getPriorityClass(priority) {
    if (priority === "High")   return "badge-high";
    if (priority === "Medium") return "badge-medium";
    return "badge-low";
}


/* =====================================================
   GET VISIBLE COMPLAINTS
   ===================================================== */

function getVisibleComplaints() {

    if (currentUser && currentUser.role === "student") {

        return complaints.filter(
            c => c.studentEmail === currentUser.email
        );

    }

    return complaints;

}


/* =====================================================
   DASHBOARD
   ===================================================== */

function updateDashboard() {

    const list = getVisibleComplaints();

    $("totalComplaints").textContent   = list.length;
    $("pendingComplaints").textContent = list.filter(c => c.status === "Pending").length;
    $("progressComplaints").textContent = list.filter(c => c.status === "In Progress").length;
    $("resolvedComplaints").textContent = list.filter(c => c.status === "Resolved").length;

    renderRecentComplaints(list);

    updateInsights(list);

}


/* =====================================================
   RECENT COMPLAINTS
   ===================================================== */

function renderRecentComplaints(list) {

    const recent = list.slice(0, 4);

    if (!recent.length) {

        $("recentComplaints").innerHTML = `
            <div class="empty-state">
                📋
                <h3>No complaints yet</h3>
                <p>Submitted complaints will appear here.</p>
            </div>
        `;

        return;

    }

    $("recentComplaints").innerHTML = recent.map(complaintCardHTML).join("");

}


/* =====================================================
   COMPLAINT CARD HTML
   ===================================================== */

function complaintCardHTML(complaint) {

    const adminControls =
        currentUser && currentUser.role === "admin"
            ? `
        <div class="admin-controls">
            <label>Update Status:</label>
            <select onchange="updateStatus('${complaint.id}', this.value)">
                <option value="Pending"     ${complaint.status === "Pending"     ? "selected" : ""}>Pending</option>
                <option value="In Progress" ${complaint.status === "In Progress" ? "selected" : ""}>In Progress</option>
                <option value="Resolved"    ${complaint.status === "Resolved"    ? "selected" : ""}>Resolved</option>
            </select>
        </div>`
            : "";

    return `
        <article class="complaint-card">
            <div class="complaint-top">
                <div>
                    <p class="complaint-title">${escapeHTML(complaint.title)}</p>
                    <span class="complaint-sub">${escapeHTML(complaint.studentName)} · Room ${escapeHTML(complaint.room)}</span>
                </div>
                <span class="badge ${getStatusClass(complaint.status)}">${complaint.status}</span>
            </div>
            <p class="complaint-desc">${escapeHTML(complaint.description)}</p>
            <div class="complaint-meta">
                <span class="badge badge-category">🤖 ${complaint.category || "—"}</span>
                <span class="badge ${getPriorityClass(complaint.priority)}">⚑ ${complaint.priority || "—"} Priority</span>
                <span class="badge badge-date">📅 ${complaint.date || "—"}</span>
            </div>
            ${adminControls}
        </article>
    `;

}


/* =====================================================
   ESCAPE HTML
   ===================================================== */

function escapeHTML(text) {
    const div = document.createElement("div");
    div.textContent = text || "";
    return div.innerHTML;
}


/* =====================================================
   RENDER ALL COMPLAINTS (with filters)
   ===================================================== */

function renderComplaints() {

    let list = getVisibleComplaints();

    const search   = $("complaintSearch").value.toLowerCase();
    const status   = $("statusFilter").value;
    const priority = $("priorityFilter").value;

    list = list.filter(c => {

        const matchSearch =
            c.title.toLowerCase().includes(search) ||
            c.description.toLowerCase().includes(search) ||
            (c.category || "").toLowerCase().includes(search);

        const matchStatus   = status   === "All" || c.status   === status;
        const matchPriority = priority === "All" || c.priority === priority;

        return matchSearch && matchStatus && matchPriority;

    });

    if (!list.length) {

        $("complaintsList").innerHTML = `
            <div class="empty-state">
                🔍
                <h3>No complaints found</h3>
                <p>Try changing your search or filters.</p>
            </div>
        `;

        return;

    }

    $("complaintsList").innerHTML = list.map(complaintCardHTML).join("");

}


/* =====================================================
   SUBMIT COMPLAINT
   ===================================================== */

$("complaintForm").addEventListener("submit", async function (e) {

    e.preventDefault();

    const studentName  = $("studentName").value.trim();
    const room         = $("roomNumber").value.trim();
    const title        = $("complaintTitle").value.trim();
    const description  = $("complaintDescription").value.trim();

    const combinedText = title + " " + description;
    const category     = detectCategory(combinedText);
    const priority     = detectPriority(combinedText);

    try {

        const res = await fetch(`${API}/complaints`, {
            method:  "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({
                studentName,
                studentEmail: currentUser.email,
                room,
                title,
                description,
                category,
                priority
            })
        });

        if (!res.ok) throw new Error("Save failed");

    } catch (err) {

        showToast("Could not save complaint. Is the backend running?");

        return;

    }

    $("complaintForm").reset();

    showToast(`Complaint submitted! AI detected: ${category} · ${priority} Priority`);

    await loadComplaints();

    showPage("complaints");

});


/* =====================================================
   UPDATE STATUS (admin)
   ===================================================== */

async function updateStatus(id, newStatus) {

    try {

        const res = await fetch(`${API}/complaints/${id}`, {
            method:  "PATCH",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ status: newStatus })
        });

        if (!res.ok) throw new Error("Update failed");

    } catch (err) {

        showToast("Could not update status.");

        return;

    }

    await loadComplaints();

    showToast("Complaint status updated ✓");

}


/* =====================================================
   NAVIGATION
   ===================================================== */

const PAGE_TITLES = {
    dashboard:    "Dashboard",
    complaints:   "All Complaints",
    newComplaint: "New Complaint",
    insights:     "AI Insights"
};

function showPage(page) {

    document.querySelectorAll(".page").forEach(s => s.classList.add("hidden"));

    const selected = $(page + "Page");

    if (selected) selected.classList.remove("hidden");

    document.querySelectorAll(".sidebar-link").forEach(btn => {
        btn.classList.toggle("active", btn.dataset.page === page);
    });

    const topbarTitle = $("topbarTitle");

    if (topbarTitle) topbarTitle.textContent = PAGE_TITLES[page] || "Dashboard";

    // Close sidebar on mobile after navigation
    document.getElementById("sidebar")?.classList.remove("open");

    if (page === "dashboard")  updateDashboard();
    if (page === "complaints") renderComplaints();
    if (page === "insights")   updateInsights(getVisibleComplaints());

}


/* =====================================================
   AI INSIGHTS
   ===================================================== */

function updateInsights(list) {

    if (!list.length) {

        $("topCategory").textContent        = "—";
        $("highPriorityCount").textContent  = "0";
        $("resolutionRate").textContent     = "0%";
        $("topArea").textContent            = "—";
        $("aiRecommendation").textContent   = "Submit complaints to generate smart recommendations.";

        return;

    }

    // Category count
    const categories = {};
    list.forEach(c => {
        categories[c.category] = (categories[c.category] || 0) + 1;
    });
    const topCategory = Object.keys(categories).sort((a, b) => categories[b] - categories[a])[0];
    $("topCategory").textContent = topCategory || "—";

    // High priority
    const high = list.filter(c => c.priority === "High").length;
    $("highPriorityCount").textContent = high;

    // Resolution rate
    const resolved = list.filter(c => c.status === "Resolved").length;
    const rate = Math.round(resolved / list.length * 100);
    $("resolutionRate").textContent = rate + "%";

    // Most affected room
    const rooms = {};
    list.forEach(c => { rooms[c.room] = (rooms[c.room] || 0) + 1; });
    const topRoom = Object.keys(rooms).sort((a, b) => rooms[b] - rooms[a])[0];
    $("topArea").textContent = "Room " + (topRoom || "—");

    // AI Recommendation
    let recommendation = "";

    if (high > 0) {
        recommendation = `There are ${high} high-priority complaint(s). Hostel management should review these issues immediately.`;
    } else if (topCategory === "Plumbing") {
        recommendation = "Plumbing complaints are the most common. Consider inspecting hostel bathrooms, taps and water pipelines.";
    } else if (topCategory === "Electrical") {
        recommendation = "Electrical complaints are recurring. A preventive inspection of lights, fans and switches is recommended.";
    } else if (topCategory === "Internet / Wi-Fi") {
        recommendation = "Internet complaints are common. Consider checking Wi-Fi coverage and network capacity.";
    } else {
        recommendation = "Keep monitoring complaint trends to identify recurring hostel maintenance problems.";
    }

    $("aiRecommendation").textContent = recommendation;

}


/* =====================================================
   LOGIN
   ===================================================== */

$("loginForm").addEventListener("submit", async function (e) {

    e.preventDefault();

    const email    = $("loginEmail").value.trim();
    const password = $("loginPassword").value;
    const role     = $("loginRole").value;

    if (!email || !password) {
        showToast("Please enter email and password.");
        return;
    }

    try {

        const res = await fetch(`${API}/login`, {
            method:  "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ email, password, role })
        });

        const data = await res.json();

        if (!res.ok) {
            showToast(data.error || "Login failed");
            return;
        }

        currentUser = data;

        localStorage.setItem("hostelCurrentUser", JSON.stringify(currentUser));

        await startApplication();

    } catch (err) {

        showToast("Cannot reach server. Is the backend running?");

    }

});


/* =====================================================
   START APPLICATION
   ===================================================== */

async function startApplication() {

    $("loginPage").classList.add("hidden");

    $("app").classList.remove("hidden");

    // Set user display
    const displayName =
        currentUser.role === "admin"
            ? "👨‍💼 Admin"
            : "👨‍🎓 " + currentUser.name;

    $("userName").textContent   = displayName;
    $("topbarRole").textContent = currentUser.role === "admin" ? "Admin" : "Student";

    // Show/hide student-only elements
    document.querySelectorAll(".student-only").forEach(el => {
        el.classList.toggle("hidden", currentUser.role !== "student");
    });

    $("welcomeTitle").textContent =
        currentUser.role === "admin"
            ? "Admin Dashboard 👨‍💼"
            : "Welcome back 👋";

    await loadComplaints();

    showPage("dashboard");

}


/* =====================================================
   LOGOUT
   ===================================================== */

$("logoutBtn").addEventListener("click", function () {

    localStorage.removeItem("hostelCurrentUser");

    currentUser  = null;
    complaints   = [];

    $("app").classList.add("hidden");

    $("loginPage").classList.remove("hidden");

    $("loginForm").reset();

    showToast("Logged out successfully.");

});


/* =====================================================
   SIDEBAR NAVIGATION
   ===================================================== */

document.querySelectorAll(".sidebar-link").forEach(btn => {
    btn.addEventListener("click", function () {
        showPage(this.dataset.page);
    });
});


/* =====================================================
   SIDEBAR MOBILE TOGGLE
   ===================================================== */

const sidebarToggle = $("sidebarToggle");
const sidebar       = document.getElementById("sidebar");

if (sidebarToggle && sidebar) {
    sidebarToggle.addEventListener("click", () => {
        sidebar.classList.toggle("open");
    });
}


/* =====================================================
   FILTERS
   ===================================================== */

$("complaintSearch").addEventListener("input",  renderComplaints);
$("statusFilter").addEventListener("change",    renderComplaints);
$("priorityFilter").addEventListener("change",  renderComplaints);


/* =====================================================
   INITIALIZE
   ===================================================== */

if (currentUser) {
    startApplication();
}
