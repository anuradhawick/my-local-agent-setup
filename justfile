set shell := ["bash", "-euo", "pipefail", "-c"]
set dotenv-load

# Show available recipes
[private]
default:
    @just --list --unsorted

# Install repo-local tools, ECC core, and verify MCP servers
setup:
    ./scripts/setup.sh

# Start repo-contained Ollama server
start:
    ./scripts/ollama.sh start

# Stop repo-contained Ollama server
stop:
    ./scripts/ollama.sh stop

# Restart repo-contained Ollama server
restart:
    ./scripts/ollama.sh restart

# Show Ollama status and loaded/installed models
status:
    ./scripts/ollama.sh status

# Tail Ollama server logs
logs lines="50":
    ./scripts/ollama.sh logs "{{lines}}"

# Start Ollama and pull both local coding models
models:
    ./scripts/ollama.sh pull

# Download latest Ollama binary repo-locally into data/ollama-bin (no sudo)
upgrade-ollama version="latest":
    ./scripts/ollama.sh upgrade "{{version}}"

# Build/update CodeGraph AST index (--local-only keeps target repo git-clean)
index dir=".":
    cd "{{dir}}" && "{{justfile_directory()}}/bin/codegraph" init -y --local-only

# Launch Pi coding agent against a project directory
pi dir="." *args:
    ./bin/agent-pi "{{dir}}" {{args}}

# Launch OpenCode against a project directory
opencode dir="." *args:
    ./bin/agent-opencode "{{dir}}" {{args}}

# Run end-to-end GPU, Ollama, tool-calling, MCP, and CodeGraph checks
verify:
    ./scripts/verify.sh

# [Optional, sudo] Enable GPU persistence mode and power cap on both 3090s
gpu-tuning:
    ./scripts/gpu-tuning.sh

# [Optional, sudo + reboot] Clone and prepare Zagitta/gpu-unlock
gpu-unlock:
    ./scripts/gpu-unlock.sh

# [Optional, ~120 GB disk] Clone q8atnight/strata-dual-3090 for 125B MoE
strata:
    ./scripts/install-strata.sh
