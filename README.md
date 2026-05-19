# Yaw · Pitch · Roll

A single-page web app that displays real-time device orientation (yaw, pitch, roll) using the browser's **DeviceOrientationEvent API**, with a 3D phone visualization and a live compass. Designed for **iPhone 12 / iOS Safari**.

---

## Files

| File | Description |
|------|-------------|
| `index.html` | Fully self-contained app — inline CSS & JS, no dependencies |

---

## Quick Local Test (Desktop Sanity Check)

```bash
python3 -m http.server 8000
# then open http://localhost:8000 in your browser
```

> **Note:** iOS motion sensors are blocked without HTTPS. This local server is only useful for checking the layout and button flow in a desktop browser. You will not see live values on an iPhone over plain HTTP.

---

## Real Test on iPhone — Deploy to Vercel (Recommended)

Vercel gives you instant HTTPS with a single command and no configuration file needed for a static `index.html`.

```bash
# 1. Install Vercel CLI (skip if already installed)
npm install -g vercel

# 2. Deploy from the project directory
cd path/to/your/project
npx vercel --prod
```

Vercel will prompt you once to log in (or create a free account), then it will deploy and print a URL like `https://your-project.vercel.app`. Open that URL on your iPhone in Safari, tap **Start**, and grant motion access.

---

## Alternative — GitHub Pages

```bash
# 1. Create a repo and push your index.html
git init
git add index.html
git commit -m "Add yaw-pitch-roll app"
git remote add origin https://github.com/YOUR_USERNAME/YOUR_REPO.git
git push -u origin main

# 2. Enable Pages in repo Settings → Pages → Source: main branch / root
```

Your app will be live at `https://YOUR_USERNAME.github.io/YOUR_REPO/` within ~60 seconds. GitHub Pages always serves over HTTPS.

---

## Troubleshooting

### The Start button does nothing / tapping it silently fails

iOS 13+ requires `DeviceOrientationEvent.requestPermission()` to be called **from within a user gesture** (a direct tap handler). If the button does nothing:

- Make sure you are opening the page in **Safari** (not Chrome, Firefox, or an in-app browser — these do not expose the permission API on iOS).
- The page **must be served over HTTPS**. HTTP silently blocks the sensors.

### Permission was denied — the popup appeared but I tapped "Don't Allow"

1. Open **Settings → Privacy & Security → Motion & Fitness** — make sure it is enabled system-wide.
2. Open **Settings → Safari → Motion & Orientation Access** and toggle it **on**.
3. Hard-reload the page in Safari (hold the refresh button → Reload Without Content Blockers, or close and reopen the tab).

The browser does **not** re-show the permission dialog after a denial; you must reset it via Settings.

### Values are all zero or the app shows `---` after tapping Start

- Double-check the URL starts with `https://`. HTTP will cause sensors to return `null` silently.
- On some devices, the first few events fire with `null` values. The app waits for the first valid event — try tilting the phone slightly.

### Signs feel inverted (tilting forward increases instead of decreases, etc.)

The axes map to physical motion on iPhone as follows:

| Value | Axis | What moves | Positive direction |
|-------|------|------------|--------------------|
| **Pitch** (`beta`) | X | Top ↔ bottom | Top tilts **away** from you |
| **Roll** (`gamma`) | Y | Left ↔ right | Right side tilts **down** |
| **Yaw** (`webkitCompassHeading`) | Z | Device rotates flat | Degrees **clockwise** from true north |

If a particular axis feels backwards for your use case, invert its sign in `onOrientation()` in `index.html` (e.g. change `e.gamma` to `-e.gamma`).

### The compass needle is off by a constant amount

`webkitCompassHeading` gives **true north** on devices with a magnetometer (iPhone 12 has one). If you are indoors near large metal objects or magnets the compass may drift. Walk outside and slowly rotate the phone in a figure-8 to recalibrate the magnetometer.

---

## How It Works

| Feature | Implementation |
|---------|---------------|
| **Smoothing** | Exponential moving average (α = 0.15) applied each sensor event; angle wrapping handled separately to avoid 0°/360° jumps |
| **Yaw source** | `event.webkitCompassHeading` (iOS, true north CW) with fallback to inverted `event.alpha` |
| **3D phone** | CSS `perspective` + `rotateX` / `rotateZ` on a `<div>`, no Three.js |
| **Compass** | SVG `<polygon>` needle rotated via `setAttribute('transform', 'rotate(...)')` |
| **iOS permission** | `DeviceOrientationEvent.requestPermission()` called only inside click handler |
