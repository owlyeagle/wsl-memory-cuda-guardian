# wsl-memory-cuda-guardian
Custom WSL2 Bash script to monitor GPU VRAM, system RAM, and Docker containers running AI workloads. Detects inference job states by parsing logs, prevents interruptions, and auto-recovers from CUDA/out-of-memory faults to maximize uptime for Stable Diffusion, or other GPU-accelerated workloads.
