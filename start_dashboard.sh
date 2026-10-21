#!/usr/bin/env bash

# CLEANUP: Kill any stuck zombie processes from previous runs before starting
echo "🧹 Cleaning up old network ports..."
pkill -f "http.server"
pkill -f "cloudflared"
sleep 2

# Kill background processes cleanly if you press Ctrl+C
trap "echo -e '\n🛑 Shutting down Tunnels & Web Server...'; pkill -f 'http.server'; pkill -f 'cloudflared'; exit" INT TERM EXIT

echo "=========================================="
echo "🌍 LAUNCHING CLOUDFLARE DASHBOARD TUNNELS"
echo "=========================================="

echo "[1/3] Starting local web server..."
python3 -m http.server 8080 > /dev/null 2>&1 &

echo "[2/3] Establishing secure Cloudflare tunnels..."
cloudflared tunnel --url http://localhost:9090 > /tmp/ros_tunnel.log 2>&1 &
cloudflared tunnel --url http://localhost:8080 > /tmp/web_tunnel.log 2>&1 &

echo "[3/3] Waiting 8 seconds for Cloudflare to assign public URLs..."
sleep 8

# Extract the generated URLs from the log files
ROS_HTTPS_URL=$(grep -o 'https://[a-zA-Z0-9-]*\.trycloudflare\.com' /tmp/ros_tunnel.log | head -n 1)
WEB_URL=$(grep -o 'https://[a-zA-Z0-9-]*\.trycloudflare\.com' /tmp/web_tunnel.log | head -n 1)

# Validate and Patch
if [ -z "$WEB_URL" ] || [ -z "$ROS_HTTPS_URL" ]; then
    echo "⚠️ ERROR: Cloudflare failed to generate URLs."
    echo "Please check your internet connection inside WSL and try again."
else
    # Convert the ROS tunnel prefix from https:// to wss://
    WSS_URL="${ROS_HTTPS_URL/https/wss}"

    # BULLETPROOF FIX: Find ANY existing ros connection URL in index.html and replace it
    sed -i -E "s|url[[:space:]]*:[[:space:]]*['\"]ws[s]?://[^'\"]+['\"]|url: '$WSS_URL'|g" index.html

    echo "=========================================="
    echo "✅ DASHBOARD ONLINE & GLOBALLY ACCESSIBLE."
    echo "📱 OPEN THIS LINK ON YOUR PHONE BROWSER:"
    echo "   🌐 $WEB_URL"
    echo "=========================================="
fi

echo "🛑 Press Ctrl+C at any time to shut down the tunnels."
wait
