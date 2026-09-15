"""One-command warehouse stack: simulation, fleet management, and control."""

from pathlib import Path

from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument, IncludeLaunchDescription, OpaqueFunction
from launch.conditions import IfCondition
from launch.launch_description_sources import PythonLaunchDescriptionSource
from launch.substitutions import LaunchConfiguration, PythonExpression
from launch_ros.substitutions import FindPackageShare


def _include(package: str, filename: str, arguments: dict, condition=None):
    return IncludeLaunchDescription(
        PythonLaunchDescriptionSource([FindPackageShare(package), '/launch/', filename]),
        launch_arguments=arguments.items(), condition=condition,
    )


def _validate(context, *_args, **_kwargs):
    mode = LaunchConfiguration('controller').perform(context)
    if mode not in ('classical', 'rl'):
        raise RuntimeError("controller must be 'classical' or 'rl'.")
    if mode == 'rl' and not Path(LaunchConfiguration('model_path').perform(context)).is_file():
        raise RuntimeError('RL mode requires an existing model_path.')
    return []


def generate_launch_description():
    count = LaunchConfiguration('robot_count')
    prefix = LaunchConfiguration('robot_prefix')
    mode = LaunchConfiguration('controller')
    is_rl = IfCondition(PythonExpression(["'", mode, "' == 'rl'"]))
    return LaunchDescription([
        DeclareLaunchArgument('robot_count', default_value='1'),
        DeclareLaunchArgument('robot_prefix', default_value='robot'),
        DeclareLaunchArgument('controller', default_value='classical', description='classical or rl'),
        DeclareLaunchArgument('model_path', default_value='', description='Validated ONNX path for RL mode'),
        DeclareLaunchArgument('provider', default_value='cpu'),
        DeclareLaunchArgument('gui', default_value='true'),
        OpaqueFunction(function=_validate),
        _include('warehouse_gazebo', 'fleet_spawn.launch.py', {
            'num_robots': count, 'robot_prefix': prefix, 'gui': LaunchConfiguration('gui'),
        }),
        _include('warehouse_fleet_manager', 'fleet_manager.launch.py', {
            'robot_count': count, 'robot_prefix': prefix,
        }),
        _include('warehouse_navigation', 'navigation_stack.launch.py', {
            'robot_count': count, 'robot_prefix': prefix,
            'start_controllers': PythonExpression(["'", mode, "' == 'classical'"]),
        }),
        _include('warehouse_rl', 'rl_inference.launch.py', {
            'robot_count': count, 'robot_prefix': prefix,
            'model_path': LaunchConfiguration('model_path'),
            'provider': LaunchConfiguration('provider'),
        }, condition=is_rl),
    ])
