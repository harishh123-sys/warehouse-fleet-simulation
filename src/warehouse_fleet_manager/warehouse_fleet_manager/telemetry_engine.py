import rclpy
from rclpy.node import Node
from nav_msgs.msg import Odometry
from std_msgs.msg import String
import json
import random
import time
from pymongo import MongoClient

class TelemetryEngine(Node):
    def __init__(self):
        super().__init__('telemetry_engine')
        
        # MongoDB Atlas Connection
        try:
            uri = "mongodb+srv://sharishh2007_db_user:harish2007@harish123.ksluvi3.mongodb.net/?appName=harish123"
            self.mongo_client = MongoClient(uri)
            self.db = self.mongo_client["warehouse_fleet"]
            self.collection = self.db["telemetry_logs"]
            self.get_logger().info("Connected to MongoDB Atlas successfully.")
        except Exception as e:
            self.get_logger().error(f"MongoDB Connection Error: {e}")

        self.robot_states = {}
        self.telemetry_pub = self.create_publisher(String, '/fleet/telemetry_stream', 10)

       # Subscribe to odometry for all 5 robots
        for i in range(1, 6):
            robot_id = f"robot_{i}"
            self.robot_states[robot_id] = {
                "payload_kg": random.uniform(50.0, 450.0),
                "base_temp": 35.0,
                "vibration_rms": 0.5,
                "battery_pct": 100.0  # <-- NEW: Battery state initialized
            }
            self.create_subscription(
                Odometry,
                f'/{robot_id}/odom',
                lambda msg, rid=robot_id: self.odom_callback(msg, rid),
                10
            )

    def odom_callback(self, msg, robot_id):
        linear_x = abs(msg.twist.twist.linear.x)
        angular_z = abs(msg.twist.twist.angular.z)
        speed = linear_x + (angular_z * 0.2)
        
        state = self.robot_states[robot_id]
        load_factor = state["payload_kg"] / 500.0
        
        # Physics Simulations
        if speed > 0.05:
            state["base_temp"] += (speed * load_factor * 0.3)
            state["battery_pct"] -= (speed * load_factor * 0.05) # <-- NEW: Battery drains when moving
        else:
            state["base_temp"] = max(35.0, state["base_temp"] - 0.1)
            
        vibration = 0.5 + (speed * load_factor * 2.5) + random.uniform(-0.05, 0.05)
        state["battery_pct"] = max(0.0, state["battery_pct"]) # Prevent negative battery
        
        temp = state["base_temp"]
        ttc = max(0.0, (85.0 - temp) / 2.0) if temp < 85.0 else 0.0
        status = "CRITICAL" if ttc == 0 else "WARNING" if ttc < 10 else "NORMAL"

        # Construct JSON data
        telemetry_data = {
            "timestamp": time.time(),
            "robot_id": robot_id,
            "velocity": round(speed, 2),
            "payload_kg": round(state["payload_kg"], 1),
            "temperature_c": round(temp, 1),
            "vibration_rms": round(vibration, 2),
            "time_to_critical_min": round(ttc, 1),
            "battery_pct": round(state["battery_pct"], 1), # <-- NEW: Included in broadcast
            "status": status
        }
        # Insert into MongoDB
        try:
            self.collection.insert_one(telemetry_data.copy())
        except Exception as e:
            self.get_logger().warn(f"Failed to log to MongoDB: {e}")
        
        # Broadcast over ROS 2 topic for the website
        json_msg = String()
        json_msg.data = json.dumps(telemetry_data)
        self.telemetry_pub.publish(json_msg)

def main():
    rclpy.init()
    node = TelemetryEngine()
    try:
        rclpy.spin(node)
    except KeyboardInterrupt:
        pass
    finally:
        node.destroy_node()
        rclpy.shutdown()

if __name__ == '__main__':
    main()