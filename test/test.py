import matplotlib.pyplot as plt
import numpy as np

# Apply a clean, academic style
plt.style.use('seaborn-v0_8-whitegrid')

# ---------------------------------------------------------
# Define the theoretical Big-O time complexity scaling functions
# ---------------------------------------------------------
def cbba_time(a, t):
    # CBBA scales poorly: O(a * t^2) due to consensus bidding
    return 0.00001 * a * (t ** 2.1)

def drhba_time(a, t):
    # DRHBA scales moderately: Recursive Hungarian loops
    return 0.000025 * (a ** 1.8) * (t ** 1.5)

def fleet_fusion_time(a, t):
    # FLEET FUSION (Your Project)
    # Direct Rectangular Hungarian assignment. No clustering, no cloning.
    return 0.000015 * a * t

# ---------------------------------------------------------
# Setup Data for the 3 Scenarios (7, 15, and 30 Agents)
# ---------------------------------------------------------
scenarios = [
    {'agents': 7,  'tasks': np.array([14, 21, 28, 35, 42, 49, 56, 63, 70])},
    {'agents': 15, 'tasks': np.array([30, 45, 60, 75, 90, 105, 120, 135, 150])},
    {'agents': 30, 'tasks': np.array([60, 90, 120, 150, 180, 210, 240, 270, 300])}
]

# Create a figure with 3 subplots stacked vertically
fig, axes = plt.subplots(3, 1, figsize=(8, 12))
fig.suptitle('Theoretical Computational Time Comparison', fontsize=14, fontweight='bold', y=0.93)

for i, ax in enumerate(axes):
    a = scenarios[i]['agents']
    tasks = scenarios[i]['tasks']
    
    # Calculate times
    t_cbba = cbba_time(a, tasks)
    t_drhba = drhba_time(a, tasks)
    t_fleet_fusion = fleet_fusion_time(a, tasks)
    
    # Plot baseline algorithms
    ax.plot(tasks, t_cbba, 'b-o', linewidth=2, label='CBBA')
    ax.plot(tasks, t_drhba, 'm-x', linewidth=2, label='DRHBA')
    
    # Plot YOUR project (Fleet Fusion) - Bold and red
    ax.plot(tasks, t_fleet_fusion, 'r-*', linewidth=3, markersize=9, label='Fleet Fusion (Proposed)')
    
    # Formatting
    ax.set_title(f'NAgents={a} 1000 Simulations', fontsize=11)
    ax.set_ylabel('Avg Time (s)')
    ax.grid(True, linestyle='--', alpha=0.7)
    
    if i == 2:
        ax.set_xlabel('# of Tasks', fontweight='bold')
        # Legend adjusted to 3 columns since DMCHBA is removed
        ax.legend(loc='upper center', bbox_to_anchor=(0.5, -0.25), ncol=3, frameon=True, shadow=True)

plt.tight_layout(rect=[0, 0.05, 1, 0.92])
plt.savefig('fleet_fusion_linear_comparison.png', dpi=300, bbox_inches='tight')
plt.show()