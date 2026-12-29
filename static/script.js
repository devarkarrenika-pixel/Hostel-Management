let currentUser = null;
let currentRole = null;
let studentCache = [];
let gatepassCache = [];
let cameraStream = null;
let movementType = null;

// Watchman Dashboard State
let html5QrCode = null;
let currentVerifiedPass = null;
let selectedMovementType = 'LEFT_HOSTEL';
let watchmanMovementsCache = [];
let watchmanEmergenciesCache = [];
let watchmanPollInterval = null;

const $ = id => document.getElementById(id);

function refreshIcons() {
    if (window.lucide && typeof window.lucide.createIcons === "function") {
        window.lucide.createIcons();
    }
}

/* =============================================
   ENHANCED TOAST NOTIFICATIONS
   ============================================= */
const TOAST_ICONS = {
    success: 'check-circle-2',
    error:   'alert-circle',
    warning: 'alert-triangle',
    info:    'info'
};

function toast(msg, type = 'info') {
    const container = $("toastContainer");
    if (!container) return;

    const item = document.createElement('div');
    item.className = `toast-item toast-${type}`;

    const iconName = TOAST_ICONS[type] || 'info';
    item.innerHTML = `
        <i data-lucide="${iconName}" class="toast-icon"></i>
        <span class="toast-msg">${escapeHtml(msg)}</span>
        <button class="toast-close" onclick="dismissToast(this.parentElement)" aria-label="Dismiss">&times;</button>
    `;
    container.appendChild(item);
    if (window.lucide) window.lucide.createIcons({ el: item });

    setTimeout(() => dismissToast(item), 4500);
}

function dismissToast(el) {
    if (!el || el.classList.contains('toast-hiding')) return;
    el.classList.add('toast-hiding');
    setTimeout(() => el.remove(), 280);
}

/* =============================================
   SKELETON LOADING HELPER
   ============================================= */
function skeletonTable(rows = 4, cols = 5) {
    const colWidths = ['60%','45%','30%','50%','25%'];
    let html = '<div class="skeleton-table">';
    for (let r = 0; r < rows; r++) {
        html += '<div style="display:flex;gap:12px;padding:10px 0;border-bottom:1px solid #f1f5f9;">';
        for (let c = 0; c < cols; c++) {
            html += `<div class="skeleton skeleton-text" style="flex:1;width:${colWidths[c % colWidths.length]}"></div>`;
        }
        html += '</div>';
    }
    html += '</div>';
    return html;
}

function emptyState(icon, title, desc) {
    return `<div class="empty-state">
        <div class="empty-state-icon"><i data-lucide="${icon}"></i></div>
        <h4>${title}</h4>
        <p>${desc}</p>
    </div>`;
}

/* =============================================
   CONVERSION EVENT TRACKING (GA4)
   ============================================= */
function trackEvent(name, params = {}) {
    if (typeof gtag !== 'undefined') {
        gtag('event', name, params);
    }
}

/* =============================================
   COOKIE CONSENT
   ============================================= */
const COOKIE_KEY = 'dpcoe_cookie_consent';

function initCookieConsent() {
    const stored = localStorage.getItem(COOKIE_KEY);
    if (!stored) {
        const banner = $("cookieBanner");
        if (banner) banner.classList.remove("hidden");
    } else {
        const prefs = JSON.parse(stored);
        if (prefs.analytics) enableAnalytics();
    }
}

function acceptAllCookies() {
    const prefs = { essential: true, analytics: true, functional: true };
    localStorage.setItem(COOKIE_KEY, JSON.stringify(prefs));
    $("cookieBanner").classList.add("hidden");
    enableAnalytics();
    toast("Cookie preferences saved.", "success");
}

function rejectCookies() {
    const prefs = { essential: true, analytics: false, functional: false };
    localStorage.setItem(COOKIE_KEY, JSON.stringify(prefs));
    $("cookieBanner").classList.add("hidden");
    toast("Optional cookies rejected.", "info");
}

function openCookiePrefs() {
    const stored = localStorage.getItem(COOKIE_KEY);
    if (stored) {
        const prefs = JSON.parse(stored);
        if ($("analyticsCookieToggle")) $("analyticsCookieToggle").checked = !!prefs.analytics;
        if ($("functionalCookieToggle")) $("functionalCookieToggle").checked = prefs.functional !== false;
    }
    const modal = $("cookiePrefModal");
    if (modal) modal.classList.remove("hidden");
}

function closeCookiePrefs() {
    const modal = $("cookiePrefModal");
    if (modal) modal.classList.add("hidden");
}

function saveCookiePrefs() {
    const prefs = {
        essential: true,
        analytics: $("analyticsCookieToggle") ? $("analyticsCookieToggle").checked : false,
        functional: $("functionalCookieToggle") ? $("functionalCookieToggle").checked : true
    };
    localStorage.setItem(COOKIE_KEY, JSON.stringify(prefs));
    $("cookieBanner").classList.add("hidden");
    closeCookiePrefs();
    if (prefs.analytics) enableAnalytics();
    toast("Cookie preferences updated.", "success");
}

function enableAnalytics() {
    // GA4 is enabled; tracking will fire on next page actions
}

/* =============================================
   BREADCRUMB NAVIGATION
   ============================================= */
function updateBreadcrumb(sectionLabel) {
    const current = $("breadcrumbCurrent");
    if (current) current.textContent = sectionLabel;
}

/* =============================================
   CONTACT FORM
   ============================================= */
function openContactForm() {
    const modal = $("contactModal");
    if (modal) modal.classList.remove("hidden");
    refreshIcons();
}

function closeContactForm() {
    const modal = $("contactModal");
    if (modal) modal.classList.add("hidden");
}

async function submitContactForm(e) {
    e.preventDefault();
    const btn = $("contactSubmitBtn");
    const origText = btn ? btn.innerHTML : '';
    if (btn) {
        btn.disabled = true;
        btn.innerHTML = '<i data-lucide="loader-2"></i> Sending...';
        refreshIcons();
    }
    try {
        const result = await api("/api/contact", {
            method: "POST",
            body: JSON.stringify({
                name: $("contactName").value,
                email: $("contactEmail").value,
                subject: $("contactSubject") ? $("contactSubject").value : 'General Enquiry',
                message: $("contactMessage").value
            })
        });
        toast(result.message || "Message sent successfully!", "success");
        $("contactForm").reset();
        closeContactForm();
        trackEvent('contact_form_submit');
    } catch (err) {
        toast(err.message || "Failed to send message. Please try again.", "error");
    } finally {
        if (btn) { btn.disabled = false; btn.innerHTML = origText; refreshIcons(); }
    }
}

async function api(url, options = {}) {
    const res = await fetch(url, {
        headers: {"Content-Type": "application/json"},
        ...options
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(data.message || `Request failed (HTTP ${res.status})`);
    return data;
}

function showLogin() {
    $("loginForm").classList.remove("hidden");
    $("registerForm").classList.add("hidden");
    $("loginTab").classList.add("active");
    $("registerTab").classList.remove("active");
}

function showRegister() {
    $("loginForm").classList.add("hidden");
    $("registerForm").classList.remove("hidden");
    $("loginTab").classList.remove("active");
    $("registerTab").classList.add("active");
}

function toggleLoginFields() {
    const role = $("loginRole").value;
    const isStaff = role === "warden" || role === "watchman";
    $("studentLoginFields").classList.toggle("hidden", isStaff);
    $("wardenLoginFields").classList.toggle("hidden", !isStaff);

    $("loginStudentId").required = !isStaff;
    $("loginUsername").required = isStaff;

    if (role === "watchman") {
        $("usernameLabel").textContent = "Security Staff Username";
        $("loginUsername").placeholder = "watchman";
    } else if (role === "warden") {
        $("usernameLabel").textContent = "Hostel Warden Username";
        $("loginUsername").placeholder = "warden";
    }

    if (isStaff) {
        $("loginStudentId").value = "";
    } else {
        $("loginUsername").value = "";
    }
}

async function fileToDataURL(file) {
    return new Promise((resolve, reject) => {
        const reader = new FileReader();
        reader.onload = () => resolve(reader.result);
        reader.onerror = reject;
        reader.readAsDataURL(file);
    });
}

async function compressImageToDataURL(file, maxDim = 800, quality = 0.85) {
    const rawUrl = await fileToDataURL(file);
    return new Promise((resolve) => {
        const img = new Image();
        img.onload = () => {
            let w = img.width;
            let h = img.height;
            if (Math.max(w, h) > maxDim) {
                const scale = maxDim / Math.max(w, h);
                w = Math.round(w * scale);
                h = Math.round(h * scale);
            }
            const canvas = document.createElement("canvas");
            canvas.width = w;
            canvas.height = h;
            const ctx = canvas.getContext("2d");
            ctx.drawImage(img, 0, 0, w, h);
            resolve(canvas.toDataURL("image/jpeg", quality));
        };
        img.onerror = () => resolve(rawUrl);
        img.src = rawUrl;
    });
}

async function registerStudent(e) {
    e.preventDefault();
    if ($("regPassword").value !== $("regConfirmPassword").value) {
        toast("Passwords do not match.", "error");
        return;
    }
    const photo = $("regPhoto").files[0];
    if (!photo) {
        toast("Please select a registration photo.", "error");
        return;
    }
    const block = $("regBlock") ? $("regBlock").value : '';
    const floor = $("regFloor") ? $("regFloor").value : '';
    if (!block || !floor) {
        toast("Please select your Block and Floor number.", "error");
        return;
    }

    const btn = $("regBtn");
    if (btn) { btn.disabled = true; }
    try {
        const data = {
            name: $("regName").value,
            student_id: $("regStudentId").value,
            room: $("regRoom").value,
            block: block,
            floor: floor,
            branch: $("regBranch").value,
            contact: $("regContact").value,
            email: $("regEmail").value,
            password: $("regPassword").value,
            photo: await compressImageToDataURL(photo)
        };
        const result = await api("/api/register", {
            method: "POST",
            body: JSON.stringify(data)
        });
        toast(result.message, "success");
        trackEvent('student_registration');
        $("registerForm").reset();
        showLogin();
    } catch (err) {
        toast(err.message, "error");
    } finally {
        if (btn) btn.disabled = false;
    }
}

async function login(e) {
    e.preventDefault();

    const role = $("loginRole").value;
    const password = $("loginPassword").value;

    const data = { role, password };

    if (role === "warden" || role === "watchman") {
        data.username = $("loginUsername").value.trim();
    } else {
        data.student_id = $("loginStudentId").value.trim();
    }

    const btn = $("loginBtn");
    if (btn) btn.disabled = true;
    try {
        const result = await api("/api/login", {
            method: "POST",
            body: JSON.stringify(data)
        });
        await loadApplication();
        toast("Login successful. Welcome back!", "success");
        trackEvent('login', { method: role });
    } catch (err) {
        toast(err.message, "error");
    } finally {
        if (btn) btn.disabled = false;
    }
}

async function loadApplication() {
    const me = await api("/api/me");
    currentRole = me.role;
    currentUser = me.student || me;

    $("authPage").classList.add("hidden");
    $("appPage").classList.remove("hidden");

    $("studentNav").classList.toggle("hidden", currentRole !== "student");
    $("wardenNav").classList.toggle("hidden", currentRole !== "warden");
    if ($("watchmanNav")) $("watchmanNav").classList.toggle("hidden", currentRole !== "watchman");

    if (currentRole === "student") {
        $("rolePill").textContent = "STUDENT";
        $("welcomeText").textContent = `Welcome back, ${currentUser.name}`;
        fillStudentProfile();
        showSection("studentDashboard");
        await refreshStudent();
    } else if (currentRole === "warden") {
        $("rolePill").textContent = "WARDEN";
        $("welcomeText").textContent = "Welcome back, Warden Office";
        showSection("wardenDashboard");
        await refreshWarden();
    } else if (currentRole === "watchman") {
        $("rolePill").textContent = "CAMPUS SECURITY";
        $("welcomeText").textContent = "Security Gatepost 1 • Main Entrance";
        showSection("watchmanDashboard");
        await refreshWatchman();
        startWatchmanAutoPoll();
    }
    refreshIcons();
}

function showSection(id) {
    document.querySelectorAll(".section").forEach(s => s.classList.add("hidden"));
    const targetSection = $(id);
    if (targetSection) targetSection.classList.remove("hidden");

    // Update active nav button
    let activeNavGroup = $("studentNav");
    if (currentRole === "warden") activeNavGroup = $("wardenNav");
    if (currentRole === "watchman") activeNavGroup = $("watchmanNav");

    if (activeNavGroup) {
        activeNavGroup.querySelectorAll(".nav-item").forEach(btn => {
            const onclickAttr = btn.getAttribute("onclick") || "";
            if (onclickAttr.includes(`'${id}'`)) {
                btn.classList.add("active");
            } else {
                btn.classList.remove("active");
            }
        });
    }

    const titles = {
        studentDashboard: "Student Dashboard",
        applySection: "Apply Gatepass",
        myGatepassesSection: "My Gatepasses",
        movementSection: "Entry / Exit Tracking",
        profileSection: "My Profile",
        wardenDashboard: "Warden Control Center",
        studentsSection: "Students Directory",
        requestsSection: "Gatepass Requests",
        historySection: "Gatepass Audit History",
        movementWardenSection: "Entry / Exit Logs",
        emergencySection: "Emergency Alerts",
        watchmanDashboard: "Security Gate Console",
        watchmanScannerSection: "QR Code Gate Scanner",
        watchmanEmergencySection: "Campus Emergency SOS Hub",
        watchmanMovementSection: "Gate Movement Register",
        allRecordsSection: "All Records — Persistent Database"
    };
    const label = titles[id] || "Dashboard";
    if ($("pageTitle")) $("pageTitle").textContent = label;
    updateBreadcrumb(label);
    trackEvent('page_view', { section: id });

    if (id === "myGatepassesSection") loadMyGatepasses();
    if (id === "movementSection") loadStudentMovements();
    if (id === "studentsSection") loadStudents();
    if (id === "requestsSection" || id === "historySection") loadWardenGatepasses();
    if (id === "movementWardenSection") loadWardenMovements();
    if (id === "emergencySection") loadEmergencies();

    // Watchman Section Handlers
    if (id === "watchmanDashboard") {
        refreshWatchman();
        loadWatchmanDashboardLogs();
    }
    if (id === "watchmanScannerSection") {
        useCurrentTime();
    }
    if (id === "watchmanEmergencySection") {
        loadWatchmanEmergencies();
    }
    if (id === "watchmanMovementSection") {
        loadWatchmanMovements();
    }

    refreshIcons();
}

function fillStudentProfile() {
    // Readonly fields in Apply form
    if ($("gpName")) $("gpName").value = currentUser.name;
    if ($("gpStudentId")) $("gpStudentId").value = currentUser.student_id;
    if ($("gpBranch")) $("gpBranch").value = currentUser.branch;

    // Hostel detail badges
    if ($("gpRoom")) $("gpRoom").textContent = currentUser.room || '—';
    if ($("gpBlock")) $("gpBlock").textContent = currentUser.block || '—';
    if ($("gpFloor")) $("gpFloor").textContent = currentUser.floor || '—';

    // Student identity card in Apply section
    const photoSrc = currentUser.photo_path ? '/' + currentUser.photo_path : '/static/favicon.svg';
    if ($("applyStudentPhoto")) $("applyStudentPhoto").src = photoSrc;
    if ($("applyStudentName")) $("applyStudentName").textContent = currentUser.name;
    if ($("applyStudentId")) $("applyStudentId").textContent = currentUser.student_id;
    if ($("applyStudentBranchTag")) $("applyStudentBranchTag").textContent = currentUser.branch;

    // Profile section
    if ($("profileName")) $("profileName").textContent = currentUser.name;
    if ($("profileId")) $("profileId").textContent = currentUser.student_id;
    if ($("profileRoom")) $("profileRoom").textContent = currentUser.room || '—';
    if ($("profileBlock")) $("profileBlock").textContent = currentUser.block || '—';
    if ($("profileFloor")) $("profileFloor").textContent = currentUser.floor || '—';
    if ($("profileBranch")) $("profileBranch").textContent = currentUser.branch;
    if ($("profileContact")) $("profileContact").textContent = currentUser.contact;
    if ($("profileEmail")) $("profileEmail").textContent = currentUser.email;
    if ($("profilePhoto")) $("profilePhoto").src = photoSrc;
}

async function refreshStudent() {
    const data = await api("/api/student/gatepasses");
    gatepassCache = data.gatepasses;
    $("sTotal").textContent = gatepassCache.length;
    $("sPending").textContent = gatepassCache.filter(x => x.status === "Pending").length;
    $("sApproved").textContent = gatepassCache.filter(x => x.status === "Approved").length;
    $("sRejected").textContent = gatepassCache.filter(x => x.status === "Rejected").length;
    populateMovementGatepasses();
}

async function applyGatepass(e) {
    e.preventDefault();
    try {
        const result = await api("/api/gatepass", {
            method: "POST",
            body: JSON.stringify({
                purpose: $("gpPurpose").value,
                leave_date: $("gpDate").value,
                leave_time: $("gpTime").value,
                days: $("gpDays").value
            })
        });
        toast(`Gatepass request ${result.gatepass_id} submitted successfully!`, "success");
        trackEvent('gatepass_submitted');
        $("gpPurpose").value = "";
        $("gpDays").value = "";
        await refreshStudent();
        showSection("myGatepassesSection");
    } catch (err) {
        toast(err.message, "error");
    }
}

async function loadMyGatepasses() {
    if ($("myGatepasses")) $("myGatepasses").innerHTML = skeletonTable(3, 6);
    const data = await api("/api/student/gatepasses");
    gatepassCache = data.gatepasses;
    let html = "";
    if (!gatepassCache.length) {
        html = emptyState('ticket', 'No gatepasses yet', 'You have not submitted any gatepass requests. Apply now to get started.');
    } else {
        html = `<table>
            <thead>
                <tr>
                    <th>Pass ID</th>
                    <th>Purpose</th>
                    <th>Leave Schedule</th>
                    <th>Days</th>
                    <th>Status</th>
                    <th>Verification QR</th>
                </tr>
            </thead>
            <tbody>`;
        gatepassCache.forEach(g => {
            html += `<tr>
                <td><strong>${g.gatepass_id}</strong></td>
                <td>${escapeHtml(g.purpose)}</td>
                <td>${g.leave_date} at ${g.leave_time}</td>
                <td>${g.days} day(s)</td>
                <td><span class="badge ${g.status}"><span class="badge-dot"></span>${g.status}</span></td>
                <td>${g.status === "Approved" ? `<button class="action-btn qr" onclick="showQRById('${g.gatepass_id}')"><i data-lucide="qr-code"></i> View QR</button>` : "<span class='muted'>N/A</span>"}</td>
            </tr>`;
        });
        html += "</tbody></table>";
    }
    $("myGatepasses").innerHTML = html;
    populateMovementGatepasses();
    refreshIcons();
}

function populateMovementGatepasses() {
    const approved = gatepassCache.filter(g => g.status === "Approved");
    $("movementGatepass").innerHTML = approved.length
        ? approved.map(g => `<option value="${g.gatepass_id}">${g.gatepass_id} - ${g.leave_date} (${escapeHtml(g.purpose)})</option>`).join("")
        : "<option value=''>No approved active gatepass available</option>";
}


async function recordMovement(type) {
    const gp = $("movementGatepass").value;

    if (!gp) {
        toast("No approved gatepass selected.", "error");
        return;
    }

    movementType = type;

    const modal = $("photoModal");
    const video = $("camera");
    const status = $("cameraStatus");
    const captureBtn = modal.querySelector(".btn-primary");

    modal.classList.remove("hidden");

    status.textContent = "Initializing camera...";
    captureBtn.disabled = true;

    try {
        // Stop any previously opened camera
        if (cameraStream) {
            cameraStream.getTracks().forEach(track => track.stop());
        }

        if (!navigator.mediaDevices?.getUserMedia) {
            throw new Error(
                "Camera unavailable. Please use HTTPS and allow camera access."
            );
        }

        cameraStream = await navigator.mediaDevices.getUserMedia({
            audio: false,
            video: {
                facingMode: "user",
                width: { ideal: 1280 },
                height: { ideal: 720 }
            }
        });

        video.srcObject = cameraStream;
        video.autoplay = true;
        video.playsInline = true;
        video.muted = true;

        // Wait until camera metadata is loaded
        await new Promise((resolve, reject) => {
            if (video.readyState >= 1) {
                resolve();
                return;
            }

            video.onloadedmetadata = resolve;

            video.onerror = () => {
                reject(new Error("Unable to load camera video."));
            };

            setTimeout(() => {
                reject(new Error("Camera loading timed out."));
            }, 12000);
        });

        await video.play();

        // Wait until actual video frames are available
        if (video.readyState < 2) {
            await new Promise(resolve => {
                video.onloadeddata = resolve;
            });
        }

        if (!video.videoWidth || !video.videoHeight) {
            throw new Error("Camera is not producing video frames.");
        }

        status.textContent =
            "Camera ready. Position your face inside the frame.";

        captureBtn.disabled = false;

    } catch (error) {
        console.error("Camera initialization:", error);

        status.textContent = error.message;

        captureBtn.disabled = true;

        if (cameraStream) {
            cameraStream.getTracks().forEach(track => track.stop());
            cameraStream = null;
        }
    }
}



async function recordMovement(type) {

    const gp = $("movementGatepass").value;

    if (!gp) {
        toast("No approved gatepass selected.", "error");
        return;
    }

    movementType = type;

    const modal = $("photoModal");
    const video = $("camera");
    const status = $("cameraStatus");
    const captureBtn = modal.querySelector(".btn-primary");

    modal.classList.remove("hidden");

    captureBtn.disabled = true;

    status.textContent = "Starting camera...";

    try {

        if (!navigator.mediaDevices?.getUserMedia) {
            throw new Error(
                "Camera unavailable. Please use HTTPS."
            );
        }

        if (cameraStream) {
            cameraStream.getTracks().forEach(
                track => track.stop()
            );
        }

        cameraStream = await navigator.mediaDevices.getUserMedia({
            audio: false,
            video: {
                facingMode: "user",
                width: { ideal: 1280 },
                height: { ideal: 720 }
            }
        });

        video.srcObject = cameraStream;
        video.muted = true;
        video.playsInline = true;

        if (video.readyState < 1) {

            await new Promise((resolve, reject) => {

                video.onloadedmetadata = resolve;

                video.onerror = () => reject(
                    new Error("Unable to load camera.")
                );

                setTimeout(() => reject(
                    new Error("Camera loading timed out.")
                ), 12000);

            });
        }

        await video.play();

        if (video.readyState < 2) {

            await new Promise(resolve => {
                video.onloadeddata = resolve;
            });
        }

        if (!video.videoWidth || !video.videoHeight) {
            throw new Error("Camera video is not ready.");
        }

        status.textContent =
            "Camera active. Position your face inside the frame.";

        captureBtn.disabled = false;

    } catch (error) {

        console.error("Camera error:", error);

        status.textContent = error.message;

        captureBtn.disabled = true;

        if (cameraStream) {
            cameraStream.getTracks().forEach(
                track => track.stop()
            );
            cameraStream = null;
        }
    }
}


async function captureAndVerify() {

    const video = $("camera");
    const canvas = $("cameraCanvas");
    const status = $("cameraStatus");

    const captureBtn = $("photoModal")
        .querySelector(".btn-primary");

    if (
        !cameraStream ||
        video.readyState < 2 ||
        !video.videoWidth ||
        !video.videoHeight
    ) {
        status.textContent =
            "Camera is not ready. Please wait.";
        return;
    }

    captureBtn.disabled = true;

    try {

        canvas.width = video.videoWidth;
        canvas.height = video.videoHeight;

        const ctx = canvas.getContext("2d");

        ctx.drawImage(
            video,
            0,
            0,
            canvas.width,
            canvas.height
        );

        const photo = canvas.toDataURL(
            "image/jpeg",
            0.92
        );

        if (photo.length < 5000) {
            throw new Error("Invalid captured image.");
        }

        status.textContent =
            "Comparing your face with your registration photo...";

        const sendMovement = async (lat, lng) => {

            try {

                const result = await api("/api/movement", {
                    method: "POST",
                    body: JSON.stringify({
                        event_type: movementType,
                        gatepass_id: $("movementGatepass").value,
                        photo: photo,
                        latitude: lat,
                        longitude: lng
                    })
                });

                toast(result.message, "success");

                closeModal();

                await loadStudentMovements();

            } catch (error) {

                console.error("Verification failed:", error);

                status.textContent = error.message;

                captureBtn.disabled = false;
            }
        };

        // GPS is optional
        if (navigator.geolocation) {

            navigator.geolocation.getCurrentPosition(
                position => sendMovement(
                    position.coords.latitude,
                    position.coords.longitude
                ),
                () => sendMovement(null, null),
                {
                    enableHighAccuracy: true,
                    timeout: 8000
                }
            );

        } else {

            sendMovement(null, null);

        }

    } catch (error) {

        status.textContent = error.message;
        captureBtn.disabled = false;

    }
}


function closeModal() {

    if (cameraStream) {

        cameraStream.getTracks().forEach(
            track => track.stop()
        );

        cameraStream = null;
    }

    $("photoModal").classList.add("hidden");

    const box = $("photoModal").querySelector(".modal-box");

    box.innerHTML = `
        <button class="close-btn" onclick="closeModal()">
            <i data-lucide="x"></i>
        </button>

        <div class="modal-header">
            <h3>Photo Verification</h3>

            <p class="muted">
                Align your face in front of the camera
                before recording entry or exit.
            </p>
        </div>

        <div class="camera-viewport">

            <video
                id="camera"
                autoplay
                playsinline
                muted>
            </video>

            <canvas
                id="cameraCanvas"
                class="hidden">
            </canvas>

            <div class="camera-overlay-frame"></div>

        </div>

        <button
            class="btn btn-primary full"
            onclick="captureAndVerify()"
            disabled>

            <i data-lucide="camera"></i>
            Capture & Verify

        </button>

        <p id="cameraStatus" class="camera-status-text">
            Camera is not started.
        </p>
    `;

    refreshIcons();
}



async function recordMovement(type) {

    const gp = $("movementGatepass").value;

    if (!gp) {
        toast("No approved gatepass selected.", "error");
        return;
    }

    movementType = type;

    const modal = $("photoModal");
    const video = $("camera");
    const status = $("cameraStatus");
    const captureBtn = modal.querySelector(".btn-primary");

    modal.classList.remove("hidden");

    captureBtn.disabled = true;

    status.textContent = "Starting camera...";

    try {

        if (!navigator.mediaDevices?.getUserMedia) {
            throw new Error(
                "Camera unavailable. Please use HTTPS."
            );
        }

        if (cameraStream) {
            cameraStream.getTracks().forEach(
                track => track.stop()
            );
        }

        cameraStream = await navigator.mediaDevices.getUserMedia({
            audio: false,
            video: {
                facingMode: "user",
                width: { ideal: 1280 },
                height: { ideal: 720 }
            }
        });

        video.srcObject = cameraStream;
        video.muted = true;
        video.playsInline = true;

        if (video.readyState < 1) {

            await new Promise((resolve, reject) => {

                video.onloadedmetadata = resolve;

                video.onerror = () => reject(
                    new Error("Unable to load camera.")
                );

                setTimeout(() => reject(
                    new Error("Camera loading timed out.")
                ), 12000);

            });
        }

        await video.play();

        if (video.readyState < 2) {

            await new Promise(resolve => {
                video.onloadeddata = resolve;
            });
        }

        if (!video.videoWidth || !video.videoHeight) {
            throw new Error("Camera video is not ready.");
        }

        status.textContent =
            "Camera active. Position your face inside the frame.";

        captureBtn.disabled = false;

    } catch (error) {

        console.error("Camera error:", error);

        status.textContent = error.message;

        captureBtn.disabled = true;

        if (cameraStream) {
            cameraStream.getTracks().forEach(
                track => track.stop()
            );
            cameraStream = null;
        }
    }
}


async function captureAndVerify() {

    const video = $("camera");
    const canvas = $("cameraCanvas");
    const status = $("cameraStatus");

    const captureBtn = $("photoModal")
        .querySelector(".btn-primary");

    if (
        !cameraStream ||
        video.readyState < 2 ||
        !video.videoWidth ||
        !video.videoHeight
    ) {
        status.textContent =
            "Camera is not ready. Please wait.";
        return;
    }

    captureBtn.disabled = true;

    try {

        canvas.width = video.videoWidth;
        canvas.height = video.videoHeight;

        const ctx = canvas.getContext("2d");

        ctx.drawImage(
            video,
            0,
            0,
            canvas.width,
            canvas.height
        );

        const photo = canvas.toDataURL(
            "image/jpeg",
            0.92
        );

        if (photo.length < 5000) {
            throw new Error("Invalid captured image.");
        }

        status.textContent =
            "Comparing your face with your registration photo...";

        const sendMovement = async (lat, lng) => {

            try {

                const result = await api("/api/movement", {
                    method: "POST",
                    body: JSON.stringify({
                        event_type: movementType,
                        gatepass_id: $("movementGatepass").value,
                        photo: photo,
                        latitude: lat,
                        longitude: lng
                    })
                });

                toast(result.message, "success");

                closeModal();

                await loadStudentMovements();

            } catch (error) {

                console.error("Verification failed:", error);

                status.textContent = error.message;

                captureBtn.disabled = false;
            }
        };

        // GPS is optional
        if (navigator.geolocation) {

            navigator.geolocation.getCurrentPosition(
                position => sendMovement(
                    position.coords.latitude,
                    position.coords.longitude
                ),
                () => sendMovement(null, null),
                {
                    enableHighAccuracy: true,
                    timeout: 8000
                }
            );

        } else {

            sendMovement(null, null);

        }

    } catch (error) {

        status.textContent = error.message;
        captureBtn.disabled = false;

    }
}


function closeModal() {

    if (cameraStream) {

        cameraStream.getTracks().forEach(
            track => track.stop()
        );

        cameraStream = null;
    }

    $("photoModal").classList.add("hidden");

    const box = $("photoModal").querySelector(".modal-box");

    box.innerHTML = `
        <button class="close-btn" onclick="closeModal()">
            <i data-lucide="x"></i>
        </button>

        <div class="modal-header">
            <h3>Photo Verification</h3>

            <p class="muted">
                Align your face in front of the camera
                before recording entry or exit.
            </p>
        </div>

        <div class="camera-viewport">

            <video
                id="camera"
                autoplay
                playsinline
                muted>
            </video>

            <canvas
                id="cameraCanvas"
                class="hidden">
            </canvas>

            <div class="camera-overlay-frame"></div>

        </div>

        <button
            class="btn btn-primary full"
            onclick="captureAndVerify()"
            disabled>

            <i data-lucide="camera"></i>
            Capture & Verify

        </button>

        <p id="cameraStatus" class="camera-status-text">
            Camera is not started.
        </p>
    `;

    refreshIcons();
}


async function loadStudentMovements() {
    const data = await api("/api/movements");
    if (!data.movements.length) {
        $("studentMovements").innerHTML = "<p class='muted' style='padding:20px;text-align:center;'>No movement logs recorded yet.</p>";
        return;
    }
    $("studentMovements").innerHTML = `<table>
        <thead>
            <tr>
                <th>Gatepass ID</th>
                <th>Movement Event</th>
                <th>Timestamp</th>
                <th>GPS Location</th>
                <th>Face Biometric</th>
            </tr>
        </thead>
        <tbody>` +
        data.movements.map(m => `<tr>
            <td><strong>${m.gatepass_id}</strong></td>
            <td><span class="badge ${m.event_type === 'EXIT' ? 'Pending' : 'Approved'}"><span class="badge-dot"></span>${m.event_type}</span></td>
            <td>${m.event_time}</td>
            <td>${locationLink(m.latitude, m.longitude)}</td>
            <td>${m.photo_verified ? '<span class="badge Approved"><span class="badge-dot"></span>Verified</span>' : '<span class="badge Rejected"><span class="badge-dot"></span>Failed</span>'}</td>
        </tr>`).join("") + "</tbody></table>";
    refreshIcons();
}

async function loadStudents() {
    if ($("studentsTable")) $("studentsTable").innerHTML = skeletonTable(4, 6);
    const data = await api("/api/warden/students");
    studentCache = data.students;
    renderStudents(studentCache);
}

function filterStudents() {
    const q = $("studentSearch").value.toLowerCase();
    renderStudents(studentCache.filter(s =>
        s.name.toLowerCase().includes(q) ||
        s.student_id.toLowerCase().includes(q) ||
        s.room.toLowerCase().includes(q)
    ));
}

function renderStudents(list) {
    if (!list.length) {
        $("studentsTable").innerHTML = emptyState('users', 'No students found', 'No students match your search criteria.');
        refreshIcons();
        return;
    }
    $("studentsTable").innerHTML = `<table>
        <thead>
            <tr>
                <th>Student Name</th>
                <th>Student ID</th>
                <th>Room No.</th>
                <th>Block</th>
                <th>Floor</th>
                <th>Branch</th>
                <th>Contact</th>
                <th>Email</th>
            </tr>
        </thead>
        <tbody>` +
        list.map(s => `<tr>
            <td><strong>${escapeHtml(s.name)}</strong></td>
            <td>${s.student_id}</td>
            <td>${s.room}</td>
            <td>${s.block || '—'}</td>
            <td>${s.floor || '—'}</td>
            <td>${s.branch}</td>
            <td>${s.contact}</td>
            <td>${s.email}</td>
        </tr>`).join("") +
        "</tbody></table>";
    refreshIcons();
}

async function loadWardenGatepasses() {
    if ($("requestsTable")) $("requestsTable").innerHTML = skeletonTable(3, 6);
    if ($("historyTable")) $("historyTable").innerHTML = skeletonTable(4, 6);
    const data = await api("/api/warden/gatepasses");
    gatepassCache = data.gatepasses;
    const pending = gatepassCache.filter(g => g.status === "Pending");

    // ── PENDING REQUESTS TABLE ──────────────────────────────────────────────
    if (!pending.length) {
        $("requestsTable").innerHTML = emptyState(
            'clipboard-check',
            'No Pending Requests',
            'All gatepass applications have been reviewed. New requests will appear here.'
        );
        refreshIcons();
    } else {
        let html = `<table>
            <thead>
                <tr>
                    <th style="min-width:220px">Student</th>
                    <th>Hostel Details</th>
                    <th>Purpose</th>
                    <th>Leave Schedule</th>
                    <th>Days</th>
                    <th>Actions</th>
                </tr>
            </thead>
            <tbody>`;

        pending.forEach(g => {
            const photo = g.photo_path ? `/${g.photo_path}` : '/static/favicon.svg';
            const hostelInfo = [
                g.room ? `Room ${g.room}` : '',
                g.block ? `Blk ${g.block}` : '',
                g.floor ? g.floor : ''
            ].filter(Boolean).join(' · ');

            html += `<tr>
                <td>
                    <div class="warden-student-cell">
                        <div class="warden-student-photo-wrap">
                            <img src="${photo}"
                                 alt="${escapeHtml(g.name)}"
                                 class="warden-student-photo"
                                 loading="lazy"
                                 onerror="this.src='/static/favicon.svg'">
                        </div>
                        <div class="warden-student-info">
                            <strong class="warden-student-name">${escapeHtml(g.name)}</strong>
                            <span class="warden-student-id">${g.student_id}</span>
                            <span class="warden-student-branch">${escapeHtml(g.branch || '')}</span>
                            ${g.contact ? `<a href="tel:${g.contact}" class="warden-student-phone">
                                <i data-lucide="phone"></i> ${g.contact}
                            </a>` : ''}
                        </div>
                    </div>
                </td>
                <td>
                    <div class="hostel-info-cell">
                        <span class="hostel-info-badge"><i data-lucide="door-closed"></i> Room ${g.room || '—'}</span>
                        ${g.block ? `<span class="hostel-info-badge"><i data-lucide="building-2"></i> Blk ${g.block}</span>` : ''}
                        ${g.floor ? `<span class="hostel-info-badge"><i data-lucide="layers"></i> ${g.floor}</span>` : ''}
                    </div>
                </td>
                <td><span class="purpose-cell">${escapeHtml(g.purpose)}</span></td>
                <td>
                    <strong>${g.leave_date}</strong><br>
                    <span class="muted" style="font-size:0.8rem">at ${g.leave_time}</span>
                </td>
                <td><span class="days-badge">${g.days}d</span></td>
                <td>
                    <div class="action-btn-group">
                        <button class="action-btn approve" onclick="updateGatepass('${g.gatepass_id}','Approved')">
                            <i data-lucide="check"></i> Approve
                        </button>
                        <button class="action-btn reject" onclick="rejectGatepass('${g.gatepass_id}')">
                            <i data-lucide="x"></i> Reject
                        </button>
                    </div>
                </td>
            </tr>`;
        });

        html += `</tbody></table>`;
        $("requestsTable").innerHTML = html;
    }

    // ── HISTORY / ALL PASSES TABLE ──────────────────────────────────────────
    if (!gatepassCache.length) {
        $("historyTable").innerHTML = emptyState('history', 'No Pass History', 'No gatepass records exist yet.');
        refreshIcons();
        return;
    }

    let histHtml = `<table>
        <thead>
            <tr>
                <th>Pass ID</th>
                <th style="min-width:180px">Student</th>
                <th>Room / Block</th>
                <th>Purpose</th>
                <th>Leave Date</th>
                <th>Return</th>
                <th>Status</th>
                <th>QR</th>
            </tr>
        </thead>
        <tbody>`;

    gatepassCache.forEach(g => {
        const photo = g.photo_path ? `/${g.photo_path}` : '/static/favicon.svg';
        histHtml += `<tr>
            <td><code style="font-size:0.78rem">${g.gatepass_id}</code></td>
            <td>
                <div class="history-student-cell">
                    <img src="${photo}"
                         alt="${escapeHtml(g.name)}"
                         class="history-student-thumb"
                         loading="lazy"
                         onerror="this.src='/static/favicon.svg'">
                    <div>
                        <strong>${escapeHtml(g.name)}</strong><br>
                        <span class="muted" style="font-size:0.75rem">${g.student_id}</span>
                    </div>
                </div>
            </td>
            <td>
                <span style="font-weight:600">${g.room || '—'}</span>
                ${g.block ? `<span class="muted"> · Blk ${g.block}</span>` : ''}
                ${g.floor ? `<br><span class="muted" style="font-size:0.75rem">${g.floor}</span>` : ''}
            </td>
            <td><span class="purpose-cell">${escapeHtml(g.purpose)}</span></td>
            <td>${g.leave_date}<br><span class="muted" style="font-size:0.75rem">at ${g.leave_time}</span></td>
            <td>${g.return_date}<br><span class="muted" style="font-size:0.75rem">${g.days}d</span></td>
            <td><span class="badge ${g.status}"><span class="badge-dot"></span>${g.status}</span>
                ${g.denial_reason ? `<br><span class="muted" style="font-size:0.72rem" title="${escapeHtml(g.denial_reason)}">
                    Reason: ${escapeHtml(g.denial_reason.slice(0,30))}${g.denial_reason.length > 30 ? '…' : ''}
                </span>` : ''}
            </td>
            <td>${g.status === "Approved"
                ? `<button class="action-btn qr" onclick="showQRById('${g.gatepass_id}')"><i data-lucide="qr-code"></i> QR</button>`
                : "<span class='muted'>—</span>"
            }</td>
        </tr>`;
    });

    histHtml += `</tbody></table>`;
    $("historyTable").innerHTML = histHtml;
    refreshIcons();
}


async function updateGatepass(id, status, reason = "") {
    try {
        await api(`/api/warden/gatepass/${id}`, {
            method: "POST",
            body: JSON.stringify({status, reason})
        });
        toast(`Gatepass ${status.toLowerCase()} successfully.`, status === 'Approved' ? 'success' : 'warning');
        trackEvent('gatepass_review', { status });
        await refreshWarden();
        loadWardenGatepasses();
    } catch (err) { toast(err.message, 'error'); }
}

function rejectGatepass(id) {
    const reason = prompt("Enter reason for rejection:") || "Not specified";
    updateGatepass(id, "Rejected", reason);
}

async function refreshWarden() {
    const s = await api("/api/stats");
    $("wStudents").textContent = s.students;
    $("wTotal").textContent = s.total;
    $("wPending").textContent = s.pending;
    $("wApproved").textContent = s.approved;
    $("wRejected").textContent = s.rejected;
    $("wEmergencies").textContent = s.emergencies;
}

async function loadWardenMovements() {
    if ($("wardenMovements")) $("wardenMovements").innerHTML = skeletonTable(4, 7);
    const data = await api("/api/movements");
    if (!data.movements.length) {
        $("wardenMovements").innerHTML = "<p class='muted' style='padding:20px;text-align:center;'>No movement logs recorded yet.</p>";
        return;
    }
    $("wardenMovements").innerHTML = `<table>
        <thead>
            <tr>
                <th>Student</th>
                <th>Room</th>
                <th>Gatepass ID</th>
                <th>Event</th>
                <th>Timestamp</th>
                <th>Location</th>
                <th>Face Biometric</th>
            </tr>
        </thead>
        <tbody>` +
        data.movements.map(m => `<tr>
            <td><strong>${escapeHtml(m.name)}</strong></td>
            <td>${m.room}</td>
            <td>${m.gatepass_id}</td>
            <td><span class="badge ${m.event_type === 'EXIT' ? 'Pending' : 'Approved'}"><span class="badge-dot"></span>${m.event_type}</span></td>
            <td>${m.event_time}</td>
            <td>${locationLink(m.latitude, m.longitude)}</td>
            <td>${m.photo_verified ? '<span class="badge Approved"><span class="badge-dot"></span>Verified</span>' : '<span class="badge Rejected"><span class="badge-dot"></span>Failed</span>'}</td>
        </tr>`).join("") + "</tbody></table>";
    refreshIcons();
}

async function loadEmergencies() {
    if ($("emergencyTable")) $("emergencyTable").innerHTML = skeletonTable(3, 8);
    const data = await api("/api/emergencies");
    $("emergencyTable").innerHTML = data.emergencies.length ? `<table>
        <thead>
            <tr>
                <th>Student</th>
                <th>Room</th>
                <th>Contact</th>
                <th>Message</th>
                <th>Location</th>
                <th>Timestamp</th>
                <th>Status</th>
                <th>Action</th>
            </tr>
        </thead>
        <tbody>` +
        data.emergencies.map(e => `<tr>
            <td><strong>${escapeHtml(e.name)}</strong><br><span class="muted">${e.student_id}</span></td>
            <td>${e.room}</td>
            <td>${e.contact}</td>
            <td>${escapeHtml(e.message)}</td>
            <td>${locationLink(e.latitude, e.longitude)}</td>
            <td>${e.created_at}</td>
            <td><span class="badge ${e.status}"><span class="badge-dot"></span>${e.status}</span></td>
            <td>${e.status === "NEW" ? `<button class="action-btn approve" onclick="resolveEmergency(${e.id})"><i data-lucide="check"></i> Resolve</button>` : "<span class='muted'>Resolved</span>"}</td>
        </tr>`).join("") + "</tbody></table>" : "<p class='muted' style='padding:20px;text-align:center;'>No active emergency alerts.</p>";
    refreshIcons();
}

async function resolveEmergency(id) {
    await api(`/api/emergency/${id}/resolve`, {method: "POST", body: "{}"});
    toast("Emergency alert marked as resolved.", "success");
    refreshWarden();
    loadEmergencies();
}

function sendEmergency() {
    const message = prompt("Emergency message:", "I need immediate assistance.") || "Student triggered an emergency alert.";
    const send = (lat, lng) => api("/api/emergency", {
        method: "POST",
        body: JSON.stringify({message, latitude: lat, longitude: lng})
    }).then(r => { toast(r.message, "warning"); trackEvent('emergency_sos'); }).catch(e => toast(e.message, "error"));

    if (navigator.geolocation) {
        navigator.geolocation.getCurrentPosition(
            p => send(p.coords.latitude, p.coords.longitude),
            () => {
                if (confirm("Location could not be obtained. Send emergency alert without location?")) send(null, null);
            },
            {enableHighAccuracy: true, timeout: 10000}
        );
    } else {
        send(null, null);
    }
}

function showQRById(id) {
    const g = gatepassCache.find(item => item.gatepass_id === id);
    if (g) showQR(g);
}

function showQR(g) {
    const modal = $("photoModal");
    modal.classList.remove("hidden");
    const box = modal.querySelector(".modal-box");
    box.innerHTML = `<button class="close-btn" onclick="closeModal()"><i data-lucide="x"></i></button>
        <div class="modal-header">
            <h3>Approved Gatepass QR Code</h3>
            <p class="muted">Present this QR code to campus security at the main gate.</p>
        </div>
        <div style="display:flex;flex-direction:column;align-items:center;justify-content:center;padding:16px;background:#f8fafc;border-radius:var(--radius-lg);border:1px solid var(--surface-border);margin-bottom:16px;">
            <div id="qrCode" style="padding:12px;background:#fff;border-radius:var(--radius-md);border:1px solid var(--surface-border);box-shadow:var(--shadow-xs)"></div>
            <div style="margin-top:14px;text-align:center;">
                <strong style="font-size:1.05rem;color:var(--text-primary);letter-spacing:0.02em;">${g.gatepass_id}</strong>
                <p style="font-size:0.875rem;color:var(--text-secondary);margin-top:2px;">${escapeHtml(g.name || (currentUser && currentUser.name) || '')} | Room ${g.room || (currentUser && currentUser.room) || 'N/A'}</p>
                <p style="font-size:0.8rem;color:var(--text-muted);margin-top:2px;">Leave: ${g.leave_date} (${g.days} day(s))</p>
            </div>
        </div>`;

    new QRCode($("qrCode"), {
        text: JSON.stringify({
            gatepass_id: g.gatepass_id,
            student_id: g.student_id,
            name: g.name || (currentUser && currentUser.name),
            room: g.room || (currentUser && currentUser.room),
            leave_date: g.leave_date,
            days: g.days,
            status: g.status
        }),
        width: 200,
        height: 200
    });
    refreshIcons();
}

function locationLink(lat, lng) {
    if (lat === null || lat === undefined || lng === null || lng === undefined) {
        return "<span class='muted'>N/A</span>";
    }
    return `<a class="map-link" target="_blank" href="https://www.google.com/maps?q=${lat},${lng}"><i data-lucide="map-pin"></i> View Map</a>`;
}

function escapeHtml(s) {
    return String(s ?? "").replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#039;'}[c]));
}

/* =========================================================================
   WATCHMAN / SECURITY GUARD DASHBOARD MODULE
   ========================================================================= */

function startWatchmanAutoPoll() {
    if (watchmanPollInterval) clearInterval(watchmanPollInterval);
    watchmanPollInterval = setInterval(async () => {
        if (currentRole === "watchman") {
            try {
                await refreshWatchman();
            } catch (e) {
                // Ignore background polling failures
            }
        }
    }, 8000);
}

async function refreshWatchman() {
    try {
        const stats = await api("/api/watchman/stats");
        if ($("wmEmergencies")) $("wmEmergencies").textContent = stats.active_emergencies || 0;
        if ($("wmTodayMovements")) $("wmTodayMovements").textContent = stats.today_movements || 0;
        if ($("wmLeftToday")) $("wmLeftToday").textContent = stats.left_today || 0;
        if ($("wmReachedToday")) $("wmReachedToday").textContent = stats.reached_today || 0;

        // Emergency banner & badge
        const count = stats.active_emergencies || 0;
        const banner = $("watchmanEmergencyBanner");
        const badge = $("watchmanEmergencyBadge");

        if (count > 0) {
            if (banner) {
                banner.classList.remove("hidden");
                $("watchmanEmergencyBannerText").textContent = 
                    `${count} student emergency distress alert${count > 1 ? 's are' : ' is'} ACTIVE! Immediate security assistance & phone contact required.`;
            }
            if (badge) {
                badge.textContent = count;
                badge.classList.remove("hidden");
            }
        } else {
            if (banner) banner.classList.add("hidden");
            if (badge) badge.classList.add("hidden");
        }
    } catch (err) {
        console.error("Watchman refresh failed:", err);
    }
}

async function loadWatchmanDashboardLogs() {
    try {
        const data = await api("/api/watchman/logs");
        const logs = data.movements || [];
        const container = $("dashboardRecentMovements");
        if (!container) return;

        if (!logs.length) {
            container.innerHTML = "<p class='muted' style='padding:24px;text-align:center;'>No gate movement logs recorded today.</p>";
            return;
        }

        // Render top 10 recent movements
        const recent = logs.slice(0, 10);
        let html = `<table>
            <thead>
                <tr>
                    <th>Time</th>
                    <th>Student</th>
                    <th>Room</th>
                    <th>Gatepass ID</th>
                    <th>Movement</th>
                    <th>Security Remark</th>
                    <th>Officer</th>
                </tr>
            </thead>
            <tbody>`;

        recent.forEach(m => {
            const isLeft = m.event_type === 'LEFT_HOSTEL' || m.event_type === 'EXIT';
            const badgeClass = isLeft ? 'warning' : 'Approved';
            const icon = isLeft ? 'log-out' : 'log-in';
            const label = isLeft ? 'LEFT HOSTEL' : 'REACHED HOSTEL';

            html += `<tr>
                <td><strong>${m.event_time}</strong></td>
                <td>
                    <div style="display:flex;align-items:center;gap:8px;">
                        <img src="${m.photo_path ? '/' + m.photo_path : '/static/favicon.svg'}" 
                             style="width:28px;height:28px;border-radius:4px;object-fit:cover;border:1px solid var(--surface-border)"
                             onerror="this.src='/static/favicon.svg'">
                        <div>
                            <strong>${escapeHtml(m.name)}</strong><br>
                            <span class="muted" style="font-size:0.75rem;">${m.student_id}</span>
                        </div>
                    </div>
                </td>
                <td>${m.room || 'N/A'}</td>
                <td><code>${m.gatepass_id}</code></td>
                <td><span class="badge ${badgeClass}"><i data-lucide="${icon}" style="width:13px;height:13px;margin-right:3px;"></i>${label}</span></td>
                <td><span style="font-size:0.875rem;color:var(--text-secondary);">${escapeHtml(m.remark || 'Gate verified')}</span></td>
                <td><span class="muted" style="font-size:0.8rem;">${escapeHtml(m.recorded_by || 'Watchman')}</span></td>
            </tr>`;
        });

        html += "</tbody></table>";
        container.innerHTML = html;
        refreshIcons();
    } catch (err) {
        console.error("Dashboard logs load error:", err);
    }
}

/* =========================================================================
   LIVE QR CODE CAMERA SCANNER
   ========================================================================= */

async function startScanner() {
    if (html5QrCode) {
        try { await html5QrCode.stop(); } catch(e) {}
    }

    $("qrReader").classList.remove("hidden");
    $("scannerInstructions").classList.add("hidden");
    $("btnStartScan").classList.add("hidden");
    $("btnStopScan").classList.remove("hidden");

    try {
        html5QrCode = new Html5Qrcode("qrReader");
        const config = { fps: 10, qrbox: { width: 250, height: 250 } };

        await html5QrCode.start(
            { facingMode: "environment" },
            config,
            async (decodedText) => {
                // Success callback
                toast("QR Code Scanned successfully!", "success");
        trackEvent('qr_scanned');
                // Stop scanner after reading
                await stopScanner();
                await verifyScannedPass(decodedText);
            },
            () => {
                // On scan failure / scanning frame (silent)
            }
        );
    } catch (err) {
        toast("Unable to access camera: " + (err.message || err));
        stopScanner();
    }
}

async function stopScanner() {
    if (html5QrCode) {
        try {
            await html5QrCode.stop();
            html5QrCode.clear();
        } catch (e) {}
        html5QrCode = null;
    }
    $("qrReader").classList.add("hidden");
    $("scannerInstructions").classList.remove("hidden");
    $("btnStartScan").classList.remove("hidden");
    $("btnStopScan").classList.add("hidden");
}

function quickVerifyPass() {
    const val = $("dashboardPassInput").value.trim();
    if (!val) {
        toast("Please enter a Gatepass ID or Student ID.");
        return;
    }
    verifyScannedPass(val, true);
}

function manualVerifyPass() {
    const val = $("manualPassInput").value.trim();
    if (!val) {
        toast("Please enter a Gatepass ID or Student ID.");
        return;
    }
    verifyScannedPass(val, false);
}

async function verifyScannedPass(rawPassData, isDashboard = false) {
    try {
        const result = await api("/api/watchman/verify-pass", {
            method: "POST",
            body: JSON.stringify({ pass_data: rawPassData })
        });

        if (!result.ok) {
            toast(result.message || "Pass verification failed.");
            return;
        }

        currentVerifiedPass = result.gatepass;
        const student = result.gatepass;
        const lastMove = result.last_movement;
        const currentState = result.current_state;

        if (isDashboard) {
            // Render on Dashboard Quick Result Box
            renderDashboardVerification(result);
            return;
        }

        // Render on Scanner Page
        showSection("watchmanScannerSection");
        $("scannerPassEmpty").classList.add("hidden");
        $("scannerPassContent").classList.remove("hidden");

        // Status badge
        const badge = $("verificationStatusBadge");
        badge.classList.remove("hidden");
        if (currentVerifiedPass.status === "Approved") {
            badge.className = "badge-status-pill approved";
            badge.innerHTML = `<i data-lucide="check-circle-2"></i> APPROVED GATEPASS VERIFIED`;
        } else {
            badge.className = "badge-status-pill warning";
            badge.innerHTML = `<i data-lucide="alert-triangle"></i> STATUS: ${currentVerifiedPass.status.toUpperCase()}`;
        }

        // Student Info
        $("scanStudentName").textContent = student.name;
        $("scanPassIdBadge").textContent = currentVerifiedPass.gatepass_id;
        $("scanStudentId").textContent = student.student_id;
        $("scanStudentRoom").textContent = student.room || "N/A";
        $("scanStudentBranch").textContent = student.branch || "N/A";
        $("scanStudentContact").textContent = student.contact || "N/A";
        $("scanStudentContactLink").href = student.contact ? `tel:${student.contact}` : "#";
        $("scanStudentPhoto").src = student.photo_path ? `/${student.photo_path}` : "/static/favicon.svg";

        // Pass Meta
        $("scanPassPurpose").textContent = currentVerifiedPass.purpose;
        $("scanPassLeaveTime").textContent = `${currentVerifiedPass.leave_date} at ${currentVerifiedPass.leave_time}`;
        $("scanPassReturnDate").textContent = `${currentVerifiedPass.return_date} (${currentVerifiedPass.days} days)`;

        // Current state
        const stateBadge = $("scanCurrentStateBadge");
        if (currentState === "LEFT_HOSTEL") {
            stateBadge.className = "state-pill outside";
            stateBadge.innerHTML = `<i data-lucide="log-out"></i> Outside Hostel (Left at ${lastMove ? lastMove.event_time : ''})`;
            selectMovementType("REACHED_HOSTEL");
            $("watchmanRemarkInput").value = "Returned to hostel safely, ID verified";
        } else {
            stateBadge.className = "state-pill inside";
            stateBadge.innerHTML = `<i data-lucide="home"></i> Inside Hostel (Ready for Exit)`;
            selectMovementType("LEFT_HOSTEL");
            $("watchmanRemarkInput").value = "Luggage verified, left campus safely";
        }

        useCurrentTime();
        refreshIcons();
        toast(`Verified: ${student.name} (${currentVerifiedPass.gatepass_id})`);
    } catch (err) {
        toast(err.message || "Gatepass not found in registry.");
    }
}

function renderDashboardVerification(result) {
    const box = $("dashboardVerificationBox");
    if (!box) return;
    box.classList.remove("hidden");

    const p = result.gatepass;
    const currentState = result.current_state;
    const lastMove = result.last_movement;
    const isApproved = p.status === "Approved";

    box.innerHTML = `
        <div class="quick-pass-card ${isApproved ? 'approved' : 'warning'}">
            <div class="quick-pass-header">
                <div style="display:flex;align-items:center;gap:12px;">
                    <img src="${p.photo_path ? '/' + p.photo_path : '/static/favicon.svg'}" 
                         style="width:48px;height:48px;border-radius:6px;object-fit:cover;border:1px solid var(--surface-border)"
                         onerror="this.src='/static/favicon.svg'">
                    <div>
                        <h4 style="font-size:1.05rem;color:var(--text-primary);margin-bottom:2px;">${escapeHtml(p.name)}</h4>
                        <div style="display:flex;align-items:center;gap:8px;font-size:0.85rem;color:var(--text-muted);">
                            <span>PRN: <strong>${p.student_id}</strong></span>
                            <span>•</span>
                            <span>Room: <strong>${p.room}</strong></span>
                            <span>•</span>
                            <span>Pass: <strong>${p.gatepass_id}</strong></span>
                        </div>
                    </div>
                </div>
                <div style="text-align:right;">
                    <span class="badge ${isApproved ? 'Approved' : 'warning'}">${p.status}</span>
                    <div style="font-size:0.8rem;color:var(--text-muted);margin-top:4px;">
                        ${currentState === 'LEFT_HOSTEL' ? '<span style="color:var(--warning);font-weight:600;">Currently Outside</span>' : '<span style="color:var(--success);font-weight:600;">Currently In Hostel</span>'}
                    </div>
                </div>
            </div>

            <div style="margin:12px 0;padding:10px 14px;background:#f8fafc;border-radius:6px;font-size:0.875rem;border:1px solid var(--surface-border);">
                <strong>Purpose:</strong> ${escapeHtml(p.purpose)} | <strong>Schedule:</strong> Leave ${p.leave_date} (${p.days}d) - Return: ${p.return_date}
                ${p.contact ? ` | <strong>Phone:</strong> <a href="tel:${p.contact}" style="color:var(--primary);font-weight:600;"><i data-lucide="phone" style="width:12px;height:12px;vertical-align:middle;"></i> ${p.contact}</a>` : ''}
            </div>

            <div style="display:flex;gap:10px;align-items:center;flex-wrap:wrap;margin-top:14px;">
                <button class="btn btn-warning-action" onclick="quickRecordMovement('${p.gatepass_id}', 'LEFT_HOSTEL')">
                    <i data-lucide="log-out"></i> Mark Left Hostel (Exit)
                </button>
                <button class="btn btn-success-action" onclick="quickRecordMovement('${p.gatepass_id}', 'REACHED_HOSTEL')">
                    <i data-lucide="log-in"></i> Mark Reached Hostel (Entry)
                </button>
                <button class="btn btn-secondary" onclick="viewInFullScanner('${p.gatepass_id}')">
                    <i data-lucide="maximize-2"></i> Custom Remark & Details
                </button>
                <button class="btn btn-secondary btn-sm" onclick="$('dashboardVerificationBox').classList.add('hidden')" style="margin-left:auto;">
                    Dismiss
                </button>
            </div>
        </div>
    `;
    refreshIcons();
}

function viewInFullScanner(gatepassId) {
    showSection("watchmanScannerSection");
    verifyScannedPass(gatepassId, false);
}

async function quickRecordMovement(gatepassId, eventType) {
    const isLeft = eventType === "LEFT_HOSTEL";
    const defaultRemark = isLeft ? "Luggage verified, left campus safely" : "Returned to hostel safely, ID verified";
    const remark = prompt(`Enter security remark for ${isLeft ? 'LEFT HOSTEL' : 'REACHED HOSTEL'}:`, defaultRemark);
    if (remark === null) return; // user cancelled

    try {
        const result = await api("/api/watchman/record-movement", {
            method: "POST",
            body: JSON.stringify({
                gatepass_id: gatepassId,
                event_type: eventType,
                remark: remark || defaultRemark,
                event_time: formatCurrentDateTime()
            })
        });

        toast(result.message || "Movement recorded successfully!");
        refreshWatchman();
        loadWatchmanDashboardLogs();
        $("dashboardVerificationBox").classList.add("hidden");
        $("dashboardPassInput").value = "";
    } catch (err) {
        toast(err.message || "Failed to record movement.");
    }
}

/* =========================================================================
   MOVEMENT ACTIONS, REMARKS & TIMESTAMPS
   ========================================================================= */

function selectMovementType(type) {
    selectedMovementType = type;
    if ($("btnTypeLeft")) $("btnTypeLeft").classList.toggle("active", type === "LEFT_HOSTEL");
    if ($("btnTypeReached")) $("btnTypeReached").classList.toggle("active", type === "REACHED_HOSTEL");
}

function setQuickRemark(text) {
    if ($("watchmanRemarkInput")) {
        $("watchmanRemarkInput").value = text;
    }
}

function formatCurrentDateTime() {
    const now = new Date();
    const pad = n => String(n).padStart(2, '0');
    return `${now.getFullYear()}-${pad(now.getMonth()+1)}-${pad(now.getDate())} ${pad(now.getHours())}:${pad(now.getMinutes())}:${pad(now.getSeconds())}`;
}

function useCurrentTime() {
    if ($("watchmanTimeInput")) {
        $("watchmanTimeInput").value = formatCurrentDateTime();
    }
}

async function submitWatchmanMovement() {
    if (!currentVerifiedPass) {
        toast("No gatepass selected. Please scan or enter a pass first.");
        return;
    }

    const gatepassId = currentVerifiedPass.gatepass_id;
    const remark = $("watchmanRemarkInput").value.trim() || "Security gate verified";
    const eventTime = $("watchmanTimeInput").value.trim() || formatCurrentDateTime();

    try {
        const result = await api("/api/watchman/record-movement", {
            method: "POST",
            body: JSON.stringify({
                gatepass_id: gatepassId,
                event_type: selectedMovementType,
                remark: remark,
                event_time: eventTime
            })
        });

        toast(result.message || "Movement and remark saved successfully!");
        refreshWatchman();
        loadWatchmanDashboardLogs();

        // Refresh the verified pass state
        await verifyScannedPass(gatepassId, false);
    } catch (err) {
        toast(err.message || "Failed to record movement.");
    }
}

/* =========================================================================
   EMERGENCY SOS NOTIFICATIONS (WITH STUDENT PHONE & LOCATION)
   ========================================================================= */

async function loadWatchmanEmergencies() {
    try {
        const data = await api("/api/watchman/emergencies");
        watchmanEmergenciesCache = data.emergencies || [];
        const container = $("watchmanEmergencyList");
        if (!container) return;

        const activeCount = watchmanEmergenciesCache.filter(e => e.status !== "RESOLVED").length;
        if ($("emergencyActiveCounter")) {
            $("emergencyActiveCounter").textContent = `${activeCount} Active Alert${activeCount === 1 ? '' : 's'}`;
        }

        if (!watchmanEmergenciesCache.length) {
            container.innerHTML = `
                <div class="empty-state-box" style="grid-column:1/-1;">
                    <div class="empty-icon-circle success">
                        <i data-lucide="shield-check"></i>
                    </div>
                    <h4>No Active Emergency Distress Alerts</h4>
                    <p class="muted">All hostel residents are safe. Any student distress alert will trigger immediately here.</p>
                </div>
            `;
            refreshIcons();
            return;
        }

        let html = "";
        watchmanEmergenciesCache.forEach(e => {
            const isResolved = e.status === "RESOLVED";
            const isPatrol = e.status === "PATROL DISPATCHED";
            const cardClass = isResolved ? "resolved" : (isPatrol ? "patrol" : "critical");

            const hasLocation = (e.latitude !== null && e.latitude !== undefined && e.longitude !== null && e.longitude !== undefined);
            const mapUrl = hasLocation ? `https://www.google.com/maps?q=${e.latitude},${e.longitude}` : "#";

            html += `
                <div class="emergency-alert-card ${cardClass}">
                    <div class="alert-card-header">
                        <div class="alert-pulse-tag ${e.status.toLowerCase().replace(' ', '-')}">
                            <i data-lucide="${isResolved ? 'check-circle' : 'alert-octagon'}"></i>
                            <span>STATUS: ${escapeHtml(e.status)}</span>
                        </div>
                        <span class="alert-time"><i data-lucide="clock"></i> ${e.created_at}</span>
                    </div>

                    <div class="alert-student-profile">
                        <img src="${e.photo_path ? '/' + e.photo_path : '/static/favicon.svg'}" 
                             alt="${escapeHtml(e.name)}" 
                             class="alert-student-photo"
                             onerror="this.src='/static/favicon.svg'">
                        <div class="alert-student-info">
                            <h4>${escapeHtml(e.name)}</h4>
                            <div class="alert-meta-line">
                                <span>PRN: <strong>${e.student_id}</strong></span>
                                <span>•</span>
                                <span>Room: <strong>${e.room || 'N/A'}</strong></span>
                                <span>•</span>
                                <span>Branch: <strong>${e.branch || 'N/A'}</strong></span>
                            </div>
                        </div>
                    </div>

                    <!-- Direct Phone Number Call Box -->
                    <div class="emergency-contact-highlight">
                        <div class="contact-info-col">
                            <span class="contact-label"><i data-lucide="phone"></i> Student Phone Number</span>
                            <span class="contact-number">${e.contact || 'No phone registered'}</span>
                        </div>
                        ${e.contact ? `
                            <a href="tel:${e.contact}" class="btn btn-call-direct">
                                <i data-lucide="phone-call"></i> Call Student Now
                            </a>
                        ` : ''}
                    </div>

                    <!-- Location Box -->
                    <div class="emergency-location-highlight">
                        <div class="location-info-col">
                            <span class="location-label"><i data-lucide="map-pin"></i> GPS Student Location</span>
                            <span class="location-coords">${hasLocation ? `Latitude: ${Number(e.latitude).toFixed(6)}, Longitude: ${Number(e.longitude).toFixed(6)}` : 'Location not available (GPS disabled)'}</span>
                        </div>
                        ${hasLocation ? `
                            <a href="${mapUrl}" target="_blank" class="btn btn-map-direct">
                                <i data-lucide="external-link"></i> Open in Google Maps
                            </a>
                        ` : ''}
                    </div>

                    <!-- Distress Message -->
                    <div class="emergency-message-box">
                        <span class="message-label"><i data-lucide="message-square"></i> Resident's Distress Message:</span>
                        <p class="message-content">"${escapeHtml(e.message || 'Student requested immediate emergency assistance.')}"</p>
                    </div>

                    <!-- Security Action Buttons -->
                    <div class="alert-actions-footer">
                        ${!isResolved ? `
                            ${!isPatrol ? `
                                <button class="btn btn-patrol-action" onclick="dispatchPatrol(${e.id})">
                                    <i data-lucide="navigation"></i> Dispatch Security Patrol
                                </button>
                            ` : `
                                <span class="patrol-active-pill"><i data-lucide="radio"></i> Patrol Dispatched</span>
                            `}
                            <button class="btn btn-resolve-action" onclick="resolveWatchmanEmergency(${e.id})">
                                <i data-lucide="check"></i> Mark Incident Resolved
                            </button>
                        ` : `
                            <span class="muted"><i data-lucide="check-check"></i> Resolved & Incident Closed</span>
                        `}
                    </div>
                </div>
            `;
        });

        container.innerHTML = html;
        refreshIcons();
    } catch (err) {
        console.error("Emergency hub error:", err);
    }
}

async function dispatchPatrol(emergencyId) {
    try {
        await api(`/api/watchman/emergency/${emergencyId}/status`, {
            method: "POST",
            body: JSON.stringify({ status: "PATROL DISPATCHED" })
        });
        toast("Security patrol dispatched! Alert status updated.");
        refreshWatchman();
        loadWatchmanEmergencies();
    } catch (err) {
        toast(err.message || "Failed to update emergency status.");
    }
}

async function resolveWatchmanEmergency(emergencyId) {
    if (!confirm("Are you sure this emergency situation has been handled and resolved?")) return;
    try {
        await api(`/api/watchman/emergency/${emergencyId}/status`, {
            method: "POST",
            body: JSON.stringify({ status: "RESOLVED" })
        });
        toast("Emergency marked as resolved.");
        refreshWatchman();
        loadWatchmanEmergencies();
    } catch (err) {
        toast(err.message || "Failed to resolve emergency.");
    }
}

/* =========================================================================
   GATE MOVEMENT AUDIT REGISTER
   ========================================================================= */

async function loadWatchmanMovements() {
    try {
        const data = await api("/api/watchman/logs");
        watchmanMovementsCache = data.movements || [];
        renderWatchmanMovements(watchmanMovementsCache);
    } catch (err) {
        console.error("Error loading movement logs:", err);
    }
}

function filterWatchmanMovements() {
    const filterType = $("movementFilterType").value;
    const query = ($("watchmanMovementSearch").value || "").toLowerCase().trim();

    let filtered = watchmanMovementsCache;

    if (filterType !== "ALL") {
        filtered = filtered.filter(m => m.event_type === filterType);
    }

    if (query) {
        filtered = filtered.filter(m =>
            (m.name && m.name.toLowerCase().includes(query)) ||
            (m.student_id && m.student_id.toLowerCase().includes(query)) ||
            (m.gatepass_id && m.gatepass_id.toLowerCase().includes(query)) ||
            (m.remark && m.remark.toLowerCase().includes(query)) ||
            (m.room && m.room.toLowerCase().includes(query))
        );
    }

    renderWatchmanMovements(filtered);
}

function renderWatchmanMovements(movements) {
    const container = $("watchmanMovementTable");
    if (!container) return;

    if (!movements.length) {
        container.innerHTML = "<p class='muted' style='padding:24px;text-align:center;'>No matching gate movement logs found.</p>";
        return;
    }

    let html = `<table>
        <thead>
            <tr>
                <th>Time & Date</th>
                <th>Student</th>
                <th>Room</th>
                <th>Gatepass ID</th>
                <th>Movement Type</th>
                <th>Security Officer Remark</th>
                <th>Recorded By</th>
                <th>GPS Location</th>
            </tr>
        </thead>
        <tbody>`;

    movements.forEach(m => {
        const isLeft = m.event_type === 'LEFT_HOSTEL' || m.event_type === 'EXIT';
        const badgeClass = isLeft ? 'warning' : 'Approved';
        const icon = isLeft ? 'log-out' : 'log-in';
        const label = isLeft ? 'LEFT HOSTEL' : 'REACHED HOSTEL';

        html += `<tr>
            <td><strong>${m.event_time}</strong></td>
            <td>
                <div style="display:flex;align-items:center;gap:8px;">
                    <img src="${m.photo_path ? '/' + m.photo_path : '/static/favicon.svg'}" 
                         style="width:32px;height:32px;border-radius:4px;object-fit:cover;border:1px solid var(--surface-border)"
                         onerror="this.src='/static/favicon.svg'">
                    <div>
                        <strong>${escapeHtml(m.name)}</strong><br>
                        <span class="muted" style="font-size:0.75rem;">${m.student_id}</span>
                        ${m.contact ? `<br><a href="tel:${m.contact}" style="font-size:0.75rem;color:var(--primary);"><i data-lucide="phone" style="width:10px;height:10px;vertical-align:middle;"></i> ${m.contact}</a>` : ''}
                    </div>
                </div>
            </td>
            <td>${m.room || 'N/A'}</td>
            <td><code>${m.gatepass_id}</code></td>
            <td><span class="badge ${badgeClass}"><i data-lucide="${icon}" style="width:13px;height:13px;margin-right:4px;"></i>${label}</span></td>
            <td><span class="movement-remark-cell">${escapeHtml(m.remark || 'Gate check verified')}</span></td>
            <td><span class="muted" style="font-size:0.8rem;">${escapeHtml(m.recorded_by || 'Watchman')}</span></td>
            <td>${locationLink(m.latitude, m.longitude)}</td>
        </tr>`;
    });

    html += "</tbody></table>";
    container.innerHTML = html;
    refreshIcons();
}

async function logout() {
    if (watchmanPollInterval) clearInterval(watchmanPollInterval);
    await api("/api/logout", {method: "POST", body: "{}"});
    location.reload();
}

window.addEventListener("load", async () => {
    try { await loadApplication(); } catch {}
    refreshIcons();
    initCookieConsent();
});

/* =============================================
   FORGOT PASSWORD FLOW
   ============================================= */

function openForgotPassword() {
    // Only show for student role
    const role = $("loginRole") ? $("loginRole").value : "student";
    if (role !== "student") {
        toast("Password reset is only available for student accounts.", "warning");
        return;
    }
    // Pre-fill student ID from login field if available
    const sid = $("loginStudentId") ? $("loginStudentId").value.trim() : "";
    if (sid && $("fpStudentId")) $("fpStudentId").value = sid;

    const modal = $("forgotPasswordModal");
    if (modal) {
        modal.classList.remove("hidden");
        refreshIcons();
        setTimeout(() => { if ($("fpStudentId")) $("fpStudentId").focus(); }, 100);
    }
}

function closeForgotPassword() {
    const modal = $("forgotPasswordModal");
    if (modal) modal.classList.add("hidden");
    if ($("forgotPasswordForm")) $("forgotPasswordForm").reset();
}

function openResetPassword(prefillToken) {
    closeForgotPassword();
    const modal = $("resetPasswordModal");
    if (modal) {
        modal.classList.remove("hidden");
        refreshIcons();
    }
    if (prefillToken && $("rpToken")) {
        $("rpToken").value = prefillToken;
    }
    // Attach live password strength meter
    const pwInput = $("rpNewPassword");
    if (pwInput) {
        pwInput.addEventListener("input", updatePasswordStrength);
    }
    setTimeout(() => {
        if ($("rpToken") && !$("rpToken").value) $("rpToken").focus();
        else if ($("rpNewPassword")) $("rpNewPassword").focus();
    }, 100);
}

function closeResetPassword() {
    const modal = $("resetPasswordModal");
    if (modal) modal.classList.add("hidden");
    if ($("resetPasswordForm")) $("resetPasswordForm").reset();
    if ($("resetTokenInfoBox")) $("resetTokenInfoBox").classList.add("hidden");
    updatePasswordStrength();
}

async function submitForgotPassword(e) {
    e.preventDefault();
    const btn = $("fpSubmitBtn");
    const origHTML = btn ? btn.innerHTML : "";
    if (btn) {
        btn.disabled = true;
        btn.innerHTML = '<i data-lucide="loader-2"></i> <span>Verifying...</span>';
        refreshIcons();
    }

    try {
        const result = await api("/api/forgot-password", {
            method: "POST",
            body: JSON.stringify({
                student_id: $("fpStudentId").value.trim(),
                email: $("fpEmail").value.trim()
            })
        });

        if (!result.ok) {
            toast(result.message || "Verification failed.", "error");
            return;
        }

        // Transition to reset modal
        openResetPassword(result.token || "");

        // Show token info box only in dev/demo mode (when email not sent)
        if (result.token && !result.email_sent) {
            const box = $("resetTokenInfoBox");
            const display = $("resetTokenDisplay");
            if (box) box.classList.remove("hidden");
            if (display) display.textContent = result.token;
            refreshIcons();
            toast("Reset code generated — copy it from the yellow box!", "warning");
        } else {
            toast(result.message || "Reset code sent to your email.", "success");
        }

    } catch (err) {
        toast(err.message || "Something went wrong. Please try again.", "error");
    } finally {
        if (btn) { btn.disabled = false; btn.innerHTML = origHTML; refreshIcons(); }
    }
}

async function submitResetPassword(e) {
    e.preventDefault();

    const newPw = $("rpNewPassword").value;
    const confirmPw = $("rpConfirmPassword").value;

    if (newPw !== confirmPw) {
        toast("Passwords do not match.", "error");
        return;
    }
    if (newPw.length < 6) {
        toast("Password must be at least 6 characters.", "error");
        return;
    }

    const btn = $("rpSubmitBtn");
    const origHTML = btn ? btn.innerHTML : "";
    if (btn) {
        btn.disabled = true;
        btn.innerHTML = '<i data-lucide="loader-2"></i> <span>Resetting...</span>';
        refreshIcons();
    }

    try {
        const result = await api("/api/reset-password", {
            method: "POST",
            body: JSON.stringify({
                token: $("rpToken").value.trim().toUpperCase(),
                new_password: newPw
            })
        });

        toast(result.message || "Password reset successfully!", "success");
        closeResetPassword();

        // Auto-fill the login student ID if we have it from the forgot-password form
        const sid = $("fpStudentId") ? $("fpStudentId").value.trim() : "";
        if (sid && $("loginStudentId")) $("loginStudentId").value = sid;
        if ($("loginPassword")) {
            $("loginPassword").value = "";
            $("loginPassword").focus();
        }
        trackEvent("password_reset_success");

    } catch (err) {
        toast(err.message || "Reset failed. Please check your code and try again.", "error");
    } finally {
        if (btn) { btn.disabled = false; btn.innerHTML = origHTML; refreshIcons(); }
    }
}

function copyResetToken() {
    const code = $("resetTokenDisplay");
    if (!code) return;
    const text = code.textContent.trim();
    navigator.clipboard.writeText(text).then(() => {
        toast("Reset code copied to clipboard!", "success");
        if ($("rpToken")) $("rpToken").value = text;
    }).catch(() => {
        // Fallback: select the element text
        const range = document.createRange();
        range.selectNode(code);
        window.getSelection().removeAllRanges();
        window.getSelection().addRange(range);
        toast("Code selected — press Ctrl+C to copy.", "info");
    });
}

/* Live password-strength meter */
function updatePasswordStrength() {
    const pw = $("rpNewPassword") ? $("rpNewPassword").value : "";
    const fill = $("pwStrengthFill");
    const label = $("pwStrengthLabel");
    if (!fill || !label) return;

    let score = 0;
    if (pw.length >= 6)  score++;
    if (pw.length >= 10) score++;
    if (/[A-Z]/.test(pw)) score++;
    if (/[0-9]/.test(pw)) score++;
    if (/[^A-Za-z0-9]/.test(pw)) score++;

    const levels = [
        { pct: "0%",  bg: "transparent", text: "" },
        { pct: "25%", bg: "#ef4444", text: "Weak" },
        { pct: "50%", bg: "#f59e0b", text: "Fair" },
        { pct: "75%", bg: "#3b82f6", text: "Good" },
        { pct: "90%", bg: "#10b981", text: "Strong" },
        { pct: "100%",bg: "#059669", text: "Very Strong" },
    ];
    const lvl = levels[Math.min(score, 5)];
    fill.style.width = pw.length === 0 ? "0%" : lvl.pct;
    fill.style.background = lvl.bg;
    label.textContent = pw.length === 0 ? "" : lvl.text;
    label.style.color = lvl.bg;
}

/* Hide "Forgot Password?" link when role is not student */
(function watchLoginRole() {
    document.addEventListener("DOMContentLoaded", () => {
        const roleSelect = $("loginRole");
        const fpRow = $("forgotPasswordRow");
        if (!roleSelect || !fpRow) return;
        function syncVisibility() {
            fpRow.style.display = roleSelect.value === "student" ? "" : "none";
        }
        roleSelect.addEventListener("change", syncVisibility);
        syncVisibility();
    });
})();



/* =====================================================
   HOSTEL COMPLAINT MANAGEMENT  (merged from HostelCare)
   All routes hit /api/complaints on the same Flask server
   ===================================================== */

let complaintsCache = [];

// ---- AI helpers (same logic as HostelCare) ----

function detectComplaintCategory(text) {
    const t = text.toLowerCase();
    const has = (words) => words.some(w => t.includes(w));
    if (has(["light","bulb","fan","switch","electric","electricity","socket","power","ac","plug"])) return "Electrical";
    if (has(["water","tap","pipe","leak","toilet","bathroom","flush","drain","shower"]))           return "Plumbing";
    if (has(["wifi","wi-fi","internet","network","router","connection"]))                           return "Internet / Wi-Fi";
    if (has(["dirty","clean","garbage","trash","dust","smell","waste"]))                            return "Cleaning";
    if (has(["food","mess","canteen","breakfast","lunch","dinner","meal"]))                         return "Food / Mess";
    if (has(["security","theft","stolen","lock","door","stranger","unsafe"]))                       return "Security";
    if (has(["bed","chair","table","desk","mattress","cupboard","furniture"]))                      return "Furniture";
    return "Other";
}

function detectComplaintPriority(text) {
    const t = text.toLowerCase();
    const highWords   = ["fire","smoke","emergency","danger","dangerous","shock","gas leak","flood","theft","stolen","unsafe","injury","injured","no water"];
    const mediumWords = ["not working","broken","leaking","slow","problem","issue","dirty","noise","wifi","internet","fan","light"];
    if (highWords.some(w => t.includes(w)))   return "High";
    if (mediumWords.some(w => t.includes(w))) return "Medium";
    return "Low";
}

function complaintStatusBadge(status) {
    const map = {
        "Pending":     "badge warning",
        "In Progress": "badge info",
        "Resolved":    "badge success"
    };
    return `<span class="${map[status] || 'badge'}" style="font-size:0.72rem;padding:3px 8px;">${status}</span>`;
}

function complaintPriorityBadge(priority) {
    const map = { High: "badge danger", Medium: "badge warning", Low: "badge success" };
    return `<span class="${map[priority] || 'badge'}" style="font-size:0.72rem;padding:3px 8px;">${priority} Priority</span>`;
}

function complaintCategoryBadge(cat) {
    return `<span class="badge info" style="font-size:0.72rem;padding:3px 8px;">${cat || '—'}</span>`;
}

function complaintItemHTML(c, showAdminControls = false) {
    const dateStr = c.created_at ? c.created_at.split('T')[0] : '—';
    const admin = showAdminControls ? `
        <div class="complaint-status-select">
            <label style="font-weight:600;white-space:nowrap;">Update Status:</label>
            <select onchange="updateComplaintStatus(${c.id}, this.value)">
                <option value="Pending"     ${c.status==="Pending"     ? "selected":""}>Pending</option>
                <option value="In Progress" ${c.status==="In Progress" ? "selected":""}>In Progress</option>
                <option value="Resolved"    ${c.status==="Resolved"    ? "selected":""}>Resolved</option>
            </select>
        </div>` : '';

    return `
    <div class="complaint-item">
        <div class="complaint-row">
            <div>
                <p class="complaint-row-title">${escapeHtml(c.title)}</p>
                <span class="muted">${escapeHtml(c.student_name || c.studentName || '')} · Room ${escapeHtml(c.room)}</span>
            </div>
            ${complaintStatusBadge(c.status)}
        </div>
        <p class="complaint-row-desc">${escapeHtml(c.description)}</p>
        <div class="complaint-row-meta">
            ${complaintCategoryBadge(c.category)}
            ${complaintPriorityBadge(c.priority)}
            <span class="badge" style="font-size:0.72rem;padding:3px 8px;background:var(--surface-hover,#f1f5f9);border:1px solid var(--surface-border,#e2e8f0);">${dateStr}</span>
        </div>
        ${admin}
    </div>`;
}

// ---- Load & render: student view ----

async function loadStudentComplaints() {
    try {
        const res  = await fetch('/api/complaints');
        const data = await res.json();
        complaintsCache = data.ok ? data.complaints : [];
    } catch {
        complaintsCache = [];
        toast("Could not load complaints.", "error");
    }
    renderStudentComplaints();
    await loadComplaintStats();
}

function renderStudentComplaints() {
    const el = $("studentComplaintsList");
    if (!el) return;
    if (!complaintsCache.length) {
        el.innerHTML = emptyState("clipboard-list", "No complaints yet", "Submit a complaint to track its resolution.");
        if (window.lucide) window.lucide.createIcons({ el });
        return;
    }
    el.innerHTML = complaintsCache.map(c => complaintItemHTML(c, false)).join('');
}

async function loadComplaintStats() {
    try {
        const res  = await fetch('/api/complaints/stats');
        const data = await res.json();
        if (data.ok) {
            const t = $("cTotal");     if (t) t.textContent = data.total;
            const p = $("cPending");   if (p) p.textContent = data.pending;
            const i = $("cInProgress"); if (i) i.textContent = data.inprogress;
            const r = $("cResolved");  if (r) r.textContent = data.resolved;
        }
    } catch { /* ignore */ }
}

// ---- Load & render: warden view ----

let wardenComplaintsCache = [];

async function loadWardenComplaints() {
    try {
        const res  = await fetch('/api/complaints');
        const data = await res.json();
        wardenComplaintsCache = data.ok ? data.complaints : [];
    } catch {
        wardenComplaintsCache = [];
        toast("Could not load complaints.", "error");
    }
    renderWardenComplaints();
    updateWardenComplaintsBadge();
}

function renderWardenComplaints() {
    const el = $("wardenComplaintsList");
    if (!el) return;

    const search = ($("wardenCSearch")?.value || "").toLowerCase();
    const status = $("wardenCStatus")?.value || "All";

    let list = wardenComplaintsCache.filter(c => {
        const matchSearch = c.title.toLowerCase().includes(search) ||
                            c.description.toLowerCase().includes(search) ||
                            (c.student_name || "").toLowerCase().includes(search);
        const matchStatus = status === "All" || c.status === status;
        return matchSearch && matchStatus;
    });

    if (!list.length) {
        el.innerHTML = emptyState("clipboard-list", "No complaints found", "Try changing your search or filter.");
        if (window.lucide) window.lucide.createIcons({ el });
        return;
    }
    el.innerHTML = list.map(c => complaintItemHTML(c, true)).join('');
}

function updateWardenComplaintsBadge() {
    const badge = $("wardenComplaintsBadge");
    if (!badge) return;
    const pending = wardenComplaintsCache.filter(c => c.status === "Pending").length;
    if (pending > 0) {
        badge.textContent = pending;
        badge.classList.remove("hidden");
    } else {
        badge.classList.add("hidden");
    }
}

// ---- Submit complaint ----

async function submitComplaint(event) {
    event.preventDefault();
    const title       = $("cTitle")?.value.trim();
    const room        = $("cRoom")?.value.trim();
    const description = $("cDescription")?.value.trim();

    if (!title || !room || !description) {
        toast("Please fill all fields.", "warning");
        return;
    }

    const combined  = title + " " + description;
    const category  = detectComplaintCategory(combined);
    const priority  = detectComplaintPriority(combined);

    const btn = $("cSubmitBtn");
    if (btn) { btn.disabled = true; btn.querySelector('span').textContent = "Submitting…"; }

    try {
        const res = await fetch('/api/complaints', {
            method:  'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ title, room, description, category, priority })
        });
        const data = await res.json();
        if (!res.ok || !data.ok) throw new Error(data.message || "Failed");

        toast(`Complaint submitted! AI detected: ${category} · ${priority} Priority`, "success");
        $("complaintSubmitForm")?.reset();
        await loadStudentComplaints();
        showSection('complaintsSection');
    } catch (err) {
        toast(err.message || "Could not submit complaint.", "error");
    } finally {
        if (btn) { btn.disabled = false; btn.querySelector('span').textContent = "Submit Complaint"; }
    }
}

// ---- Update status (warden) ----

async function updateComplaintStatus(id, newStatus) {
    try {
        const res = await fetch(`/api/complaints/${id}`, {
            method:  'PATCH',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ status: newStatus })
        });
        const data = await res.json();
        if (!res.ok || !data.ok) throw new Error("Update failed");
        toast("Complaint status updated ✓", "success");
        await loadWardenComplaints();
    } catch {
        toast("Could not update status.", "error");
    }
}

// ---- Hook into showSection to auto-load complaints ----
(function patchShowSection() {
    const _orig = window.showSection;
    if (typeof _orig !== 'function') return;

    window.showSection = function(id) {
        _orig(id);
        if (id === 'complaintsSection')      loadStudentComplaints();
        if (id === 'wardenComplaintsSection') loadWardenComplaints();
        if (id === 'allRecordsSection')       loadAllRecords();
    };
})();

/* =============================================
   ALL RECORDS (Warden) — Persistent Database View
   ============================================= */
let _allRecordsCache = { students: [], movements: [], gatepasses: [] };
let _allRecordsTab = 'students';

async function loadAllRecords() {
    const content = $('allRecordsContent');
    if (content) content.innerHTML = skeletonTable(5, 5);
    try {
        const data = await api('/api/warden/all-records');
        _allRecordsCache = data;
        // Update summary stats
        if ($('arStudents'))  $('arStudents').textContent  = data.summary.total_students;
        if ($('arGatepasses')) $('arGatepasses').textContent = data.summary.total_gatepasses;
        if ($('arMovements')) $('arMovements').textContent  = data.summary.total_movements;
        renderAllRecordsTab();
    } catch (err) {
        if (content) content.innerHTML = `<div class="empty-state"><p style="color:var(--danger)">Failed to load records: ${escapeHtml(err.message)}</p></div>`;
    }
}

function switchAllRecordsTab(tab) {
    _allRecordsTab = tab;
    ['students','movements','gatepasses'].forEach(t => {
        const btn = $('arTab' + t.charAt(0).toUpperCase() + t.slice(1));
        if (btn) btn.classList.toggle('active', t === tab);
    });
    renderAllRecordsTab();
}

function filterAllRecords() {
    renderAllRecordsTab();
}

function renderAllRecordsTab() {
    const q = ($('allRecordsSearch')?.value || '').toLowerCase().trim();
    const content = $('allRecordsContent');
    if (!content) return;

    if (_allRecordsTab === 'students') {
        const rows = _allRecordsCache.students.filter(s =>
            !q ||
            (s.name||'').toLowerCase().includes(q) ||
            (s.student_id||'').toLowerCase().includes(q) ||
            (s.room||'').toLowerCase().includes(q) ||
            (s.branch||'').toLowerCase().includes(q) ||
            (s.email||'').toLowerCase().includes(q) ||
            (s.contact||'').toLowerCase().includes(q)
        );
        if (!rows.length) {
            content.innerHTML = emptyState('users', 'No Students Found', 'No registered students match your search.');
            refreshIcons();
            return;
        }
        let html = `<table class="data-table" role="grid">
            <thead><tr>
                <th>#</th><th>Student ID</th><th>Name</th><th>Room</th><th>Block / Floor</th>
                <th>Branch</th><th>Contact</th><th>Email</th><th>Registered On</th>
            </tr></thead><tbody>`;
        rows.forEach((s, i) => {
            html += `<tr>
                <td class="muted">${i + 1}</td>
                <td><span class="pass-id-tag">${escapeHtml(s.student_id)}</span></td>
                <td><strong>${escapeHtml(s.name)}</strong></td>
                <td>${escapeHtml(s.room || '—')}</td>
                <td>${escapeHtml((s.block || '—') + ' / ' + (s.floor || '—'))}</td>
                <td>${escapeHtml(s.branch || '—')}</td>
                <td><a href="tel:${escapeHtml(s.contact)}" class="phone-link">${escapeHtml(s.contact || '—')}</a></td>
                <td>${escapeHtml(s.email || '—')}</td>
                <td class="muted">${escapeHtml((s.created_at || '').replace('T', ' '))}</td>
            </tr>`;
        });
        html += '</tbody></table>';
        content.innerHTML = html;

    } else if (_allRecordsTab === 'movements') {
        const rows = _allRecordsCache.movements.filter(m =>
            !q ||
            (m.name||'').toLowerCase().includes(q) ||
            (m.student_id||'').toLowerCase().includes(q) ||
            (m.event_type||'').toLowerCase().includes(q) ||
            (m.remark||'').toLowerCase().includes(q) ||
            (m.recorded_by||'').toLowerCase().includes(q) ||
            (m.gatepass_id||'').toLowerCase().includes(q)
        );
        if (!rows.length) {
            content.innerHTML = emptyState('arrow-left-right', 'No Movements Found', 'No gate movements match your search.');
            refreshIcons();
            return;
        }
        let html = `<table class="data-table" role="grid">
            <thead><tr>
                <th>#</th><th>Gatepass ID</th><th>Student</th><th>Room</th><th>Event</th>
                <th>Time</th><th>Recorded By</th><th>Remark</th><th>Photo Verified</th>
            </tr></thead><tbody>`;
        rows.forEach((m, i) => {
            const isExit = m.event_type === 'LEFT_HOSTEL' || m.event_type === 'EXIT';
            const badgeCls = isExit ? 'Rejected' : 'Approved';
            const label = m.event_type === 'LEFT_HOSTEL' ? '⬆ Left Hostel'
                : m.event_type === 'REACHED_HOSTEL' ? '⬇ Reached Hostel'
                : m.event_type === 'EXIT' ? '⬆ Exit'
                : '⬇ Entry';
            html += `<tr>
                <td class="muted">${i + 1}</td>
                <td><span class="pass-id-tag">${escapeHtml(m.gatepass_id || '—')}</span></td>
                <td><strong>${escapeHtml(m.name || m.student_id)}</strong><br><small class="muted">${escapeHtml(m.student_id)}</small></td>
                <td>${escapeHtml(m.room || '—')}</td>
                <td><span class="badge ${badgeCls}">${label}</span></td>
                <td>${escapeHtml((m.event_time || '').replace('T', ' '))}</td>
                <td>${escapeHtml(m.recorded_by || '—')}</td>
                <td>${escapeHtml(m.remark || '—')}</td>
                <td>${m.photo_verified ? '<span class="badge Approved">✓ Yes</span>' : '<span class="muted">No</span>'}</td>
            </tr>`;
        });
        html += '</tbody></table>';
        content.innerHTML = html;

    } else if (_allRecordsTab === 'gatepasses') {
        const rows = _allRecordsCache.gatepasses.filter(g =>
            !q ||
            (g.name||'').toLowerCase().includes(q) ||
            (g.student_id||'').toLowerCase().includes(q) ||
            (g.gatepass_id||'').toLowerCase().includes(q) ||
            (g.purpose||'').toLowerCase().includes(q) ||
            (g.status||'').toLowerCase().includes(q)
        );
        if (!rows.length) {
            content.innerHTML = emptyState('ticket', 'No Gatepasses Found', 'No gatepass records match your search.');
            refreshIcons();
            return;
        }
        let html = `<table class="data-table" role="grid">
            <thead><tr>
                <th>#</th><th>Gatepass ID</th><th>Student</th><th>Purpose</th>
                <th>Leave Date</th><th>Return Date</th><th>Days</th><th>Status</th><th>Applied On</th>
            </tr></thead><tbody>`;
        rows.forEach((g, i) => {
            const sCls = g.status === 'Approved' ? 'badge-success' : g.status === 'Rejected' ? 'badge-danger' : 'badge-warning';            html += `<tr>
                <td class="muted">${i + 1}</td>
                <td><span class="pass-id-tag">${escapeHtml(g.gatepass_id)}</span></td>
                <td><strong>${escapeHtml(g.name || g.student_id)}</strong><br><small class="muted">${escapeHtml(g.student_id)}</small></td>
                <td>${escapeHtml(g.purpose || '—')}</td>
                <td>${escapeHtml(g.leave_date || '—')} ${escapeHtml(g.leave_time || '')}</td>
                <td>${escapeHtml(g.return_date || '—')}</td>
                <td>${escapeHtml(String(g.days || '—'))}</td>
                <td><span class="badge ${sCls}">${escapeHtml(g.status)}</span></td>
                <td class="muted">${escapeHtml((g.created_at || '').replace('T', ' '))}</td>
            </tr>`;
        });
        html += '</tbody></table>';
        content.innerHTML = html;
    }
    refreshIcons();
}


// =============================================
// EDITORIAL CAMPUS CAROUSEL
// =============================================
let carouselIndex = 0;
let carouselTimer = null;

function initCampusCarousel() {
    const carousel = $("campusCarousel");
    if (!carousel) return;
    const slides = carousel.querySelectorAll(".carousel-slide");
    const dotsContainer = $("carouselDots");
    if (!slides.length || !dotsContainer) return;

    dotsContainer.innerHTML = "";
    slides.forEach((_, idx) => {
        const dot = document.createElement("button");
        dot.type = "button";
        dot.className = "carousel-dot" + (idx === 0 ? " active" : "");
        dot.setAttribute("aria-label", `Go to slide ${idx + 1}`);
        dot.onclick = () => goToCarousel(idx);
        dotsContainer.appendChild(dot);
    });

    if (carouselTimer) clearInterval(carouselTimer);
    carouselTimer = setInterval(() => moveCarousel(1), 5500);
}

function goToCarousel(idx) {
    const carousel = $("campusCarousel");
    if (!carousel) return;
    const slides = carousel.querySelectorAll(".carousel-slide");
    const dots = carousel.querySelectorAll(".carousel-dot");
    if (!slides.length) return;

    carouselIndex = (idx + slides.length) % slides.length;
    slides.forEach((s, i) => s.classList.toggle("active", i === carouselIndex));
    dots.forEach((d, i) => d.classList.toggle("active", i === carouselIndex));
}

function moveCarousel(step) {
    goToCarousel(carouselIndex + step);
}

document.addEventListener("DOMContentLoaded", initCampusCarousel);
