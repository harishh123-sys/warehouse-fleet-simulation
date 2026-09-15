#!/usr/bin/env bash
set -eo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
workspace=$(cd -- "$script_dir/.." && pwd)

controller=${CONTROLLER:-classical}
model_path=${MODEL_PATH:-}
provider=${PROVIDER:-cpu}
gui=${GUI:-false}
task_timeout=${TASK_TIMEOUT:-120}

# Keep acceptance traffic and Gazebo entities isolated from any interactive
# stack the operator may already have running. Callers may override either.
export ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-$((100 + $$ % 100))}
gazebo_master_port=${GAZEBO_MASTER_PORT:-$((12000 + $$ % 1000))}
export GAZEBO_MASTER_URI=${GAZEBO_MASTER_URI:-http://127.0.0.1:${gazebo_master_port}}

source /opt/ros/humble/setup.bash
source "$workspace/install/setup.bash"

set -u

if [[ "$controller" != classical && "$controller" != rl ]]; then
  printf 'CONTROLLER must be classical or rl; got %s.\n' "$controller" >&2
  exit 2
fi

if [[ "$controller" == rl && ! -f "$model_path" ]]; then
  printf 'RL acceptance requires MODEL_PATH pointing to an existing ONNX model.\n' >&2
  exit 2
fi

test_dir=$(mktemp -d)
launcher_pid=''
result_pid=''

cleanup() {
  status=$?

  if [[ -n "$result_pid" ]] && kill -0 "$result_pid" 2>/dev/null; then
    kill "$result_pid" 2>/dev/null || true
  fi

  if [[ -n "$launcher_pid" ]] && kill -0 "$launcher_pid" 2>/dev/null; then
    kill -INT -- "-$launcher_pid" 2>/dev/null || true

    for _ in $(seq 1 50); do
      kill -0 "$launcher_pid" 2>/dev/null || break
      sleep 0.1
    done

    if kill -0 "$launcher_pid" 2>/dev/null; then
      kill -TERM -- "-$launcher_pid" 2>/dev/null || true

      for _ in $(seq 1 20); do
        kill -0 "$launcher_pid" 2>/dev/null || break
        sleep 0.1
      done
    fi

    if kill -0 "$launcher_pid" 2>/dev/null; then
      kill -KILL -- "-$launcher_pid" 2>/dev/null || true
    fi

    wait "$launcher_pid" 2>/dev/null || true
  fi

  if (( status != 0 )); then
    printf 'FAILED: Gazebo acceptance exited with status %d. Diagnostics follow.\n' "$status" >&2

    for artifact in "$test_dir"/*; do
      [[ -f "$artifact" ]] || continue

      printf '\n--- %s ---\n' "$(basename "$artifact")" >&2
      tail -n 300 "$artifact" >&2 || true
    done
  fi

  rm -rf -- "$test_dir"
  return "$status"
}

trap cleanup EXIT INT TERM

# Build launch arguments.
# model_path is passed ONLY when using the RL controller.
launch_args=(
  robot_count:=1
  controller:="$controller"
  gui:="$gui"
  provider:="$provider"
)

if [[ "$controller" == rl ]]; then
  launch_args+=(model_path:="$model_path")
fi

setsid ros2 launch warehouse_gazebo system.launch.py \
  "${launch_args[@]}" \
  >"$test_dir/system.log" 2>&1 &

launcher_pid=$!

contains_line() {
  local expected=$1
  local content=$2
  grep -Fqx -- "$expected" <<<"$content"
}

# Wait for the warehouse stack to become ready.
for _ in $(seq 1 45); do
  services=$(ros2 service list --no-daemon 2>/dev/null || true)
  topics=$(ros2 topic list --no-daemon --no-daemon 2>/dev/null || true)

  if contains_line '/fleet/assign_task' "$services" &&
     contains_line '/robot_1/scan' "$topics" &&
     contains_line '/robot_1/odom' "$topics"; then
    break
  fi

  if ! kill -0 "$launcher_pid" 2>/dev/null; then
    printf 'Warehouse launch process exited before readiness.\n' >&2
    exit 3
  fi

  sleep 1
done

# Verify required services/topics after readiness.
services=$(ros2 service list --no-daemon 2>/dev/null || true)
topics=$(ros2 topic list --no-daemon --no-daemon 2>/dev/null || true)

contains_line '/fleet/assign_task' "$services"
contains_line '/robot_1/scan' "$topics"
contains_line '/robot_1/odom' "$topics"

# Verify LiDAR.
timeout 10 ros2 topic echo --no-daemon /robot_1/scan \
  --once \
  --field range_max \
  --no-daemon \
  >"$test_dir/scan.txt"

grep -q '12.0' "$test_dir/scan.txt"

# Verify odometry.
timeout 10 ros2 topic echo --no-daemon /robot_1/odom \
  --once \
  --no-daemon \
  >"$test_dir/odom.txt"

# Wait for the task result in the background.
timeout "$task_timeout" ros2 topic echo --no-daemon /robot_1/task_result \
  --once \
  --no-daemon \
  >"$test_dir/result.txt" &

result_pid=$!

sleep 1

# Submit pickup/drop-off task.
ros2 service call /fleet/assign_task \
  warehouse_interfaces/srv/AssignTask \
  "{task: {task_id: acceptance_001, pickup_pose: {header: {frame_id: robot_1/odom}, pose: {position: {x: -4.0, y: -4.5}, orientation: {w: 1.0}}}, dropoff_pose: {header: {frame_id: robot_1/odom}, pose: {position: {x: -3.0, y: -4.5}, orientation: {w: 1.0}}}, priority: 100, status: 0}, robot_id: robot_1}" \
  >"$test_dir/assignment.txt"

grep -q 'accepted=True' "$test_dir/assignment.txt"

# Wait for task result.
wait "$result_pid"
result_pid=''

grep -q '^outcome: 0$' "$test_dir/result.txt"

# Verify IDLE recovery.
timeout 10 ros2 topic echo --no-daemon /robot_1/status \
  --once \
  --no-daemon \
  >"$test_dir/status.txt"

grep -q '^state: 0$' "$test_dir/status.txt"
grep -q "^current_task_id: ''$" "$test_dir/status.txt"

printf 'SUCCESS: Gazebo %s control, LiDAR, assignment, physical motion, task result, and IDLE recovery passed (ROS_DOMAIN_ID=%s, GAZEBO_MASTER_URI=%s).\n' \
  "$controller" "$ROS_DOMAIN_ID" "$GAZEBO_MASTER_URI"