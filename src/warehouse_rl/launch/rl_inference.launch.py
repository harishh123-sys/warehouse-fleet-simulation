from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument, OpaqueFunction
from launch.substitutions import LaunchConfiguration
from launch_ros.actions import Node


def _nodes(context, *_args, **_kwargs):
    count = int(LaunchConfiguration('robot_count').perform(context))
    prefix = LaunchConfiguration('robot_prefix').perform(context)
    model_path = LaunchConfiguration('model_path').perform(context)
    provider = LaunchConfiguration('provider').perform(context)
    return [Node(
        package='warehouse_rl', executable='onnx_policy_node',
        namespace=f'{prefix}_{index}', name='onnx_policy_node', output='screen',
        parameters=[{'robot_id': f'{prefix}_{index}', 'model_path': model_path,
                     'provider': provider, 'require_validation': True, 'use_sim_time': False}],
    ) for index in range(1, count + 1)]


def generate_launch_description():
    return LaunchDescription([
        DeclareLaunchArgument('robot_count', default_value='1'),
        DeclareLaunchArgument('robot_prefix', default_value='robot'),
        DeclareLaunchArgument('model_path', description='Absolute path to warehouse_policy.onnx'),
        DeclareLaunchArgument('provider', default_value='cpu', description='cpu or cuda'),
        OpaqueFunction(function=_nodes),
    ])
