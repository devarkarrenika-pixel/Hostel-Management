# DPCOE Hostel Gatepass Administration Portal

Official campus movement, leave verification, and safety management system for Dhole Patil College of Engineering (DPCOE), Wagholi, Pune.

## System Overview
- **Student Portal**: Electronic leave applications, dynamic verification QR code generation, movement check-in/out with live OpenCV biometric face matching, and real-time emergency SOS broadcast.
- **Warden Command Center**: Real-time pass application reviews, student residential directory, movement audit trail, and emergency alert resolution.
- **Watchman / Campus Security Dashboard**: Live QR code camera scanning at main gate checkpoints, real-time emergency SOS notifications with student contact numbers and exact GPS coordinates, and movement logging for student departure (left hostel) and arrival (reached hostel) with custom remarks and exact timestamps.

## Production Launch Checklist
- [x] Connected Custom Domain: `gatepass.dpcoe.ac.in`
- [x] Vector Favicon Installed (`static/favicon.svg` and `/favicon.ico`)
- [x] Removed all AI generation tags / Made with AI badges
- [x] Comprehensive Student Privacy Policy (`/privacy`)
- [x] Comprehensive Campus Movement Terms & Conditions (`/terms`)
- [x] Professional institutional design without purple gradients, pill buttons, or emoji icons
- [x] Zero em dashes, zero vague slogans, and zero fake counters

## Default Credentials
- **Hostel Warden**: `warden` / `warden123`
- **Security Guard / Watchman**: `watchman` / `watchman123`

## Running Locally

```bash
pip install -r requirements.txt
python app.py
```

Open `http://127.0.0.1:5000` or configure your local hosts file to point `gatepass.dpcoe.ac.in` to `127.0.0.1`.

## Custom Domain Setup

To point your custom collegiate domain (`gatepass.dpcoe.ac.in`):

1. **DNS Records**:
   - `A` Record: `gatepass.dpcoe.ac.in` -> Production Server IP
   - `CNAME` Record: `www.gatepass.dpcoe.ac.in` -> `gatepass.dpcoe.ac.in`
2. **Environment Variable**:
   Set `CUSTOM_DOMAIN=gatepass.dpcoe.ac.in` in your deployment environment.
3. **Nginx Reverse Proxy & SSL (Certbot)**:
   ```nginx
   server {
       server_name gatepass.dpcoe.ac.in;
       listen 80;
       return 301 https://$host$request_uri;
   }

   server {
       server_name gatepass.dpcoe.ac.in;
       listen 443 ssl http2;
       ssl_certificate /etc/letsencrypt/live/gatepass.dpcoe.ac.in/fullchain.pem;
       ssl_certificate_key /etc/letsencrypt/live/gatepass.dpcoe.ac.in/privkey.pem;

       location / {
           proxy_pass http://127.0.0.1:5000;
           proxy_set_header Host $host;
           proxy_set_header X-Real-IP $remote_addr;
           proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
           proxy_set_header X-Forwarded-Proto $scheme;
       }
   }
   ```