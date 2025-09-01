#!/bin/bash
# WSL Memory and CUDA Guardian
# Monitors VRAM/RAM and manages Docker container health for GPU workloads
# Originally developed for RTX 5070 Ti (16GB VRAM) but configurable for other GPUs
# Optimized for RTX 5090 (32GB VRAM) and high-end configurations
# - Monitors VRAM/RAM usage with configurable thresholds
# - Scans container logs for OOM/CUDA errors  
# - Detects job lifecycle and avoids interference
# - Performs emergency cleanup/restart when safe

# Configuration Variables - Customize these for your environment
CONTAINER="your-container-name"           # Change to your Docker container name
GUARDIAN_LOG="/var/log/memory-guardian.log"
CHECK_INTERVAL=30                         # Check interval in seconds

# GPU Configuration (RTX 5070 Ti defaults - see examples below for other GPUs)
VRAM_TOTAL_MB=16384                      # Total GPU VRAM in MB (16GB for RTX 5070 Ti)
VRAM_EMERGENCY_MB=14336                  # Emergency threshold (87.5% of 16GB)
VRAM_STUCK_CYCLES=3                      # Cycles before emergency cleanup

# RTX 5090 Configuration Example (32GB VRAM) - Uncomment and adjust as needed:
# VRAM_TOTAL_MB=32768                    # 32GB VRAM for RTX 5090
# VRAM_EMERGENCY_MB=28672                # 28GB threshold (87.5% of 32GB)
# VRAM_STUCK_CYCLES=4                    # More cycles for larger memory
# CHECK_INTERVAL=45                      # Longer intervals for stable workloads

# System Configuration
RAM_CRITICAL_MB=87040                    # System RAM critical threshold in MB (85GB)
                                        # For RTX 5090 systems, consider: RAM_CRITICAL_MB=131072 (128GB)

# Internal variables
stuck_count=0
job_in_progress=0
last_job_time=0

# Initialize log file
touch "$GUARDIAN_LOG"
chmod 644 "$GUARDIAN_LOG"

# Logging function
logmsg() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$GUARDIAN_LOG"
}

# Get current VRAM usage in MB
get_vram_mb() {
    local val
    val=$(/usr/lib/wsl/lib/nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits 2>&1 | head -1)
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] DEBUG: nvidia-smi output: '$val'" >> "$GUARDIAN_LOG"
    if [[ "$val" =~ ^[0-9]+$ ]]; then
        echo "$val"
    else
        echo "0"
    fi
}

# Get current RAM usage in MB
get_ram_mb() {
    free -m | awk '/^Mem:/ {print $3}'
}

# Check container logs for CUDA/memory errors
check_for_cuda_errors() {
    docker logs "$CONTAINER" --since 5m 2>/dev/null | grep -E -i 'out of memory|cuda driver error|INTERNAL ASSERT FAILED|CUDACachingAllocator|nan was produced' >/dev/null
    return $?
}

# Detect job start - CUSTOMIZE THIS for your application's log patterns
check_for_job_start() {
    # Example patterns - modify these to match your application
    docker logs "$CONTAINER" --since 30s 2>/dev/null | grep -qE 'job.*(start|begin|request|received)|processing.*request|inference.*start'
    return $?
}

# Detect job completion - CUSTOMIZE THIS for your application's log patterns  
check_for_job_done() {
    # Example patterns - modify these to match your application
    docker logs "$CONTAINER" --since 30s 2>/dev/null | grep -qE 'job.*(done|complete|finish)|inference.*complete|processing.*complete'
    return $?
}

# Check if a job is currently active
is_job_active() {
    [ "$job_in_progress" -eq 1 ] && [ $(( $(date +%s) - last_job_time )) -lt 900 ]
}

# Emergency cleanup procedure
emergency_vram_cleanup() {
    logmsg "🚨 Emergency VRAM cleanup triggered..."
    
    # Stop and remove container
    docker stop "$CONTAINER" 2>/dev/null || true
    docker rm "$CONTAINER" 2>/dev/null || true

    # Clear CUDA cache using Python/PyTorch
    python3 -c "
import torch, gc, ctypes
print('🔧 Clearing CUDA cache...')
if torch.cuda.is_available():
    torch.cuda.empty_cache()
    torch.cuda.synchronize()
    torch.cuda.ipc_collect()
    for i in range(torch.cuda.device_count()):
        torch.cuda.set_device(i)
        torch.cuda.empty_cache()
        torch.cuda.reset_peak_memory_stats(i)
[gc.collect() for _ in range(5)]
try: ctypes.CDLL('libc.so.6').malloc_trim(0)
except: pass
" 2>/dev/null || true

    # System memory cleanup
    sudo sync
    echo 3 | sudo tee /proc/sys/vm/drop_caches >/dev/null
    sudo rm -rf /dev/shm/sem.* /dev/shm/cuda* /dev/shm/torch* 2>/dev/null || true
    
    # GPU reset (RTX 5070 Ti, RTX 5090, and other modern NVIDIA GPUs)
    /usr/lib/wsl/lib/nvidia-smi --gpu-reset -i 0 2>/dev/null || true
    
    logmsg "✅ VRAM emergency cleanup completed."
}

# Detect GPU model for informational logging
detect_gpu_model() {
    local gpu_name
    gpu_name=$(/usr/lib/wsl/lib/nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -1)
    echo "$gpu_name"
}

# Main monitoring loop
GPU_MODEL=$(detect_gpu_model)
logmsg "Starting WSL Memory and CUDA Guardian for container: $CONTAINER"
logmsg "Detected GPU: $GPU_MODEL"
logmsg "GPU Configuration: ${VRAM_TOTAL_MB}MB VRAM, Emergency threshold ${VRAM_EMERGENCY_MB}MB"
logmsg "System Configuration: RAM critical threshold ${RAM_CRITICAL_MB}MB, Check interval ${CHECK_INTERVAL}s"

while true; do
    vram=$(get_vram_mb)
    ram=$(get_ram_mb)

    logmsg "Status: VRAM=${vram}MB/${VRAM_TOTAL_MB}MB, RAM=${ram}MB"

    # Check for critical RAM usage
    if [ "$ram" -ge "$RAM_CRITICAL_MB" ]; then
        logmsg "WARNING: RAM usage critical: ${ram}MB"
    fi

    # Job start detection
    if check_for_job_start; then
        job_in_progress=1
        last_job_time=$(date +%s)
        logmsg "Detected new job. Marking job as in progress."
    fi

    # Job completion detection
    if check_for_job_done; then
        job_in_progress=0
        logmsg "Detected job completion. Marking job as not in progress."
    fi

    # Job timeout fallback (15 minutes)
    if [ "$job_in_progress" -eq 1 ] && [ $(( $(date +%s) - last_job_time )) -gt 900 ]; then
        job_in_progress=0
        logmsg "Job timeout after 15 minutes. Marking job as not in progress."
    fi

    # CUDA/PyTorch error detection
    if check_for_cuda_errors; then
        if is_job_active; then
            logmsg "Detected CUDA error, but job in progress. Delaying restart."
        else
            logmsg "Detected CUDA OOM/allocator error. Performing emergency cleanup."
            emergency_vram_cleanup
            stuck_count=0
            sleep 30
            continue
        fi
    fi

    # VRAM stuck detection and cleanup
    if [[ "$vram" =~ ^[0-9]+$ ]] && [ "$vram" -ge "$VRAM_EMERGENCY_MB" ]; then
        stuck_count=$((stuck_count+1))
        logmsg "VRAM above emergency threshold: ${vram}MB (cycle $stuck_count/${VRAM_STUCK_CYCLES})"
        
        if [ "$stuck_count" -ge "$VRAM_STUCK_CYCLES" ]; then
            if is_job_active; then
                logmsg "VRAM stuck high, but job in progress. Delaying restart."
            else
                logmsg "VRAM stuck high for ${stuck_count} cycles. Performing emergency cleanup."
                emergency_vram_cleanup
                stuck_count=0
                sleep 30
                continue
            fi
        fi
    else
        stuck_count=0
    fi

    sleep $CHECK_INTERVAL
done
