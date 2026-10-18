#!/usr/bin/env bash

# Kill background processes cleanly if you press Ctrl+C
trap "echo -e '\n🛑 Shutting down Fleet System...'; kill 0; exit" INT TERM EXIT

echo "=========================================="
echo "🚀 INITIALIZING AMR FLEET PLATFORM"
echo "=========================================="

source /opt/ros/humble/setup.bash
source ~/warehouse_ws/install/setup.bash
export CYCLONEDDS_URI='<CycloneDDS><Domain><Discovery><ParticipantIndex>auto</ParticipantIndex><MaxAutoParticipantIndex>100</MaxAutoParticipantIndex></Discovery></Domain></CycloneDDS>'

echo "[1/3] Booting Gazebo Simulation (6 Robots)..."
ros2 launch warehouse_gazebo system.launch.py robot_count:=6 controller:=classical gui:=true > /dev/null 2>&1 &
sleep 6 

echo "[2/3] Starting ROS 2 Web Bridge (Port 9090)..."
ros2 launch rosbridge_server rosbridge_websocket_launch.xml > /dev/null 2>&1 &
sleep 3

echo "[3/3] Starting Multi-Modal Telemetry Engine..."
python3 src/warehouse_fleet_manager/warehouse_fleet_manager/telemetry_engine.py &

echo "=========================================="
echo "✅ SYSTEM ONLINE."
echo "🌐 You can now open the index.html file on your Windows Desktop!"
echo "🛑 Press Ctrl+C at any time to shut down the entire system."
echo "=========================================="
wait