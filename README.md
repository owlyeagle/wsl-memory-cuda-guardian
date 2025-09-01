# wsl-memory-cuda-guardian

**wsl-memory-cuda-guardian** is a robust Bash script for WSL2 environments that monitors GPU VRAM, system RAM, and the health of Docker containers running CUDA workloads (such as Stable Diffusion, AI/ML inference, or other GPU-accelerated applications). The script automatically detects job states by parsing container logs, prevents interruptions during active jobs, and triggers emergency recovery and cleanup routines to maximize uptime and reliability.

*Originally developed and tested on an RTX 5070 Ti (16GB VRAM) system with Intel 14900K and 96GB RAM, but easily configurable for other GPU configurations including the RTX 5090.*

---

## Features

- **Real-time monitoring** of GPU VRAM and system RAM usage with configurable thresholds
- **Automatic detection** of CUDA out-of-memory errors, allocation failures, and critical faults via log scanning
- **Job awareness:** Detects when inference jobs start and complete by parsing container logs
- **Safe auto-recovery:** Triggers container restarts and cleanups only when safe (no active job)
- **Emergency cleanup:** Comprehensive VRAM/RAM clearing, GPU reset, and container restart procedures
- **Comprehensive logging** of all monitoring events and recovery actions
- **Configurable thresholds** for VRAM, RAM, and timing parameters
- **Includes optimized WSL2 configuration** for high-performance AI workloads

## Use Cases

- Prevents extended downtimes for AI/ML Docker workers on WSL2
- Maintains high availability for GPU-accelerated inference workloads
- Reduces manual intervention by automating container health management
- Ideal for Stable Diffusion, machine learning training, or any CUDA-based Docker applications

---

## Requirements

- **WSL2** (Windows Subsystem for Linux 2)
- **NVIDIA GPU** with CUDA support and drivers (tested on RTX 5070 Ti 16GB, optimized for RTX 5090)
- **Docker** with running containers for your GPU workloads
- **nvidia-smi** accessible within WSL2 environment
- **Python3** with PyTorch (for CUDA cache clearing)
- **Bash shell** (version 4.0+)

---

## Installation

1. Clone this repository:
   ```bash
   git clone https://github.com/owlyeagle/wsl-memory-cuda-guardian.git
   cd wsl-memory-cuda-guardian
   ```

2. **Configure WSL2 for optimal performance:**
   ```bash
   # Copy the included .wslconfig to your Windows user directory
   cp .wslconfig /mnt/c/Users/YourUsername/.wslconfig
   
   # Restart WSL2 from Windows PowerShell (as Administrator)
   wsl --shutdown
   wsl
   ```

3. Make the script executable:
   ```bash
   chmod +x memory-guardian.sh
   ```

4. Configure the script variables at the top of the file to match your environment:
   ```bash
   CONTAINER="your-container-name"        # Your Docker container name
   VRAM_TOTAL_MB=16384                   # Your GPU VRAM in MB (16GB for RTX 5070 Ti)
   VRAM_EMERGENCY_MB=14336               # Emergency threshold (87.5% of 16GB)
   RAM_CRITICAL_MB=87040                 # System RAM critical threshold
   ```

---

## Configuration

### Script Configuration

Edit the following variables in `memory-guardian.sh` to customize for your environment:

| Variable | Description | Default (RTX 5070 Ti) |
|----------|-------------|----------------------|
| `CONTAINER` | Name of your Docker container to monitor | `"your-container-name"` |
| `GUARDIAN_LOG` | Path to log file | `"/var/log/memory-guardian.log"` |
| `CHECK_INTERVAL` | Monitoring interval in seconds | `30` |
| `VRAM_TOTAL_MB` | Total GPU VRAM in MB | `16384` (16GB) |
| `VRAM_EMERGENCY_MB` | VRAM threshold for emergency cleanup | `14336` (14GB/87.5%) |
| `VRAM_STUCK_CYCLES` | Cycles before triggering stuck VRAM cleanup | `3` |
| `RAM_CRITICAL_MB` | System RAM critical warning threshold | `87040` (85GB) |

### WSL2 Configuration (.wslconfig)

The included `.wslconfig` file is optimized for high-performance AI workloads. Copy it to your Windows user directory (`C:\Users\YourUsername\.wslconfig`) and restart WSL2.

**Current configuration (Intel 14900K, 96GB RAM, RTX 5070 Ti):**
- **Memory**: 88GB allocated to WSL2 (8GB reserved for Windows)
- **Processors**: 16 logical cores (optimal for 14900K)
- **Swap**: 8GB minimal swap
- **Experimental features**: Gradual memory reclaim, sparse VHD

### GPU-Specific Configuration Examples

**For different NVIDIA GPUs, adjust VRAM settings accordingly:**

```bash
# RTX 5090 (32GB VRAM) - RECOMMENDED SETTINGS
VRAM_TOTAL_MB=32768
VRAM_EMERGENCY_MB=28672   # 87.5% of 32GB
RAM_CRITICAL_MB=131072    # 128GB for high-end systems

# RTX 4090 (24GB VRAM)
VRAM_TOTAL_MB=24576
VRAM_EMERGENCY_MB=21504   # 87.5% of 24GB

# RTX 5070 Ti (16GB VRAM) - TESTED CONFIGURATION
VRAM_TOTAL_MB=16384
VRAM_EMERGENCY_MB=14336   # 87.5% of 16GB

# RTX 4080 (16GB VRAM) 
VRAM_TOTAL_MB=16384
VRAM_EMERGENCY_MB=14336   # 87.5% of 16GB

# RTX 4070 Ti (12GB VRAM)
VRAM_TOTAL_MB=12288
VRAM_EMERGENCY_MB=10752   # 87.5% of 12GB

# RTX 4060 Ti (8GB VRAM)
VRAM_TOTAL_MB=8192
VRAM_EMERGENCY_MB=7168    # 87.5% of 8GB
```

### RTX 5090 Optimal Configuration

For the RTX 5090 with its massive 32GB VRAM, consider these additional optimizations:

```bash
# RTX 5090 Configuration (32GB VRAM)
CONTAINER="your-ai-container"
VRAM_TOTAL_MB=32768
VRAM_EMERGENCY_MB=28672      # 28GB threshold (87.5%)
VRAM_STUCK_CYCLES=4          # Allow more cycles due to larger memory
RAM_CRITICAL_MB=131072       # 128GB for high-end workstations
CHECK_INTERVAL=45            # Longer intervals for stable high-memory workloads
```

**Corresponding .wslconfig for RTX 5090 systems:**
```ini
[wsl2]
memory=120GB              # For 128GB+ systems
processors=20             # For high-end CPUs (13900K/14900K)
swap=16GB
```

### Log Pattern Customization

Modify these functions to match your application's log patterns:

- `check_for_job_start()` - Detects when a new job begins
- `check_for_job_done()` - Detects when a job completes
- `check_for_cuda_errors()` - Detects CUDA/memory errors

---

## Usage

### Run in Foreground
```bash
./memory-guardian.sh
```

### Run in Background
```bash
./memory-guardian.sh &
```

### Run as a Service
Create a systemd service for automatic startup:

```bash
sudo cp memory-guardian.sh /usr/local/bin/
sudo chmod +x /usr/local/bin/memory-guardian.sh

# Create service file
sudo tee /etc/systemd/system/memory-guardian.service > /dev/null <<EOF
[Unit]
Description=WSL Memory and CUDA Guardian
After=docker.service

[Service]
Type=simple
ExecStart=/usr/local/bin/memory-guardian.sh
Restart=always
User=root

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable memory-guardian.service
sudo systemctl start memory-guardian.service
```

---

## Example Log Output

```
[2025-09-01 14:23:54] Starting WSL Memory and CUDA Guardian for container: ai-worker
[2025-09-01 14:23:54] Detected GPU: NVIDIA GeForce RTX 5070 Ti
[2025-09-01 14:23:54] Configuration: VRAM 16384MB, Emergency threshold 14336MB, RAM critical 87040MB
[2025-09-01 14:23:54] Status: VRAM=8192MB/16384MB, RAM=32000MB
[2025-09-01 14:24:24] Detected new job. Marking job as in progress.
[2025-09-01 14:26:41] Detected job completion. Marking job as not in progress.
[2025-09-01 14:30:15] VRAM above emergency threshold: 14500MB (cycle 1/3)
[2025-09-01 14:30:45] VRAM above emergency threshold: 14500MB (cycle 2/3)
[2025-09-01 14:31:15] VRAM stuck high for 3 cycles. Performing emergency cleanup.
[2025-09-01 14:31:18] 🚨 Emergency VRAM cleanup triggered...
[2025-09-01 14:31:22] ✅ VRAM emergency cleanup completed.
```

---

## How It Works

1. **Monitoring Loop**: Continuously checks VRAM and RAM usage every 30 seconds
2. **Job Detection**: Parses container logs to identify when jobs start and complete
3. **Error Detection**: Scans logs for CUDA errors, out-of-memory conditions, and allocation failures
4. **Safe Recovery**: Only triggers cleanup when no job is active to prevent data loss
5. **Emergency Cleanup**: 
   - Stops and removes the Docker container
   - Clears CUDA cache using PyTorch
   - Drops system memory caches
   - Resets GPU state
   - Cleans up shared memory segments

---

## Tested Configuration

This script was developed and tested on:
- **CPU**: Intel Core i9-14900K (24 cores/32 threads)
- **GPU**: NVIDIA RTX 5070 Ti (16GB VRAM)
- **RAM**: 96GB DDR5
- **OS**: WSL2 (Ubuntu 22.04)
- **Use Case**: AI inference workloads (Stable Diffusion, etc.)
- **Date**: September 2025

**RTX 5090 Ready**: Includes optimized settings for the RTX 5090's 32GB VRAM configuration.

---

## Troubleshooting

### Common Issues

**Script can't find nvidia-smi:**
```bash
# Verify nvidia-smi path in WSL2
which nvidia-smi
# Update the path in get_vram_mb() function if needed
```

**Permission errors:**
```bash
# Run with appropriate permissions
sudo ./memory-guardian.sh
```

**Container not found:**
```bash
# Verify your container name
docker ps
# Update CONTAINER variable in script
```

**Wrong VRAM detection:**
```bash
# Check your GPU's actual VRAM
nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits
# Update VRAM_TOTAL_MB accordingly
```

**WSL2 performance issues:**
```bash
# Check current WSL2 memory allocation
cat /proc/meminfo | grep MemTotal
# Verify .wslconfig is applied (restart WSL2 if needed)
wsl --shutdown && wsl
```

**RTX 5090 specific:**
```bash
# Verify 32GB VRAM detection
nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits
# Should show 32768 MB for RTX 5090
```

### Logs

Check the guardian log for detailed information:
```bash
tail -f /var/log/memory-guardian.log
```

---

## Contributing

Contributions are welcome! Please feel free to submit issues, feature requests, or pull requests.

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

---

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

---

## Author

Created and maintained by [owlyeagle](https://github.com/owlyeagle).

*Developed on Intel 14900K + RTX 5070 Ti (16GB VRAM) + 96GB RAM for reliable AI workload management. Optimized for RTX 5090 (32GB VRAM) configurations.*

---

## Acknowledgments

- Designed for WSL2 environments with NVIDIA GPU support
- Optimized for AI/ML inference workloads and container management
- Built with reliability and automation in mind
- Tested extensively on high-VRAM GPU configurations
- Ready for next-generation RTX 5090 deployments
- Includes WSL2 performance optimizations for high-end systems
