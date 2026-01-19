#!/usr/bin/env bash
set -euo pipefail

BASE="/Users/tonyakihlstadius/Documents/Orion/Orion Codebase RAG/repos"
RAG_DIR="/Users/tonyakihlstadius/Documents/Orion/Orion Codebase RAG/rag"

tmux new-session -d -s eco -c "${BASE}/ios-dashboard" -n ios-dashboard

# Edge Apps
tmux new-window -t eco -n ios-finance           -c "${BASE}/ios-finance"
tmux new-window -t eco -n ios-browser           -c "${BASE}/ios-browser"
tmux new-window -t eco -n ios-dating            -c "${BASE}/ios-dating"
tmux new-window -t eco -n ios-social-networking -c "${BASE}/ios-social-networking"
tmux new-window -t eco -n ios-tasks             -c "${BASE}/ios-tasks"
tmux new-window -t eco -n ios-calendar          -c "${BASE}/ios-calendar"
tmux new-window -t eco -n ios-email             -c "${BASE}/ios-email"
tmux new-window -t eco -n ios-communication     -c "${BASE}/ios-communication"
tmux new-window -t eco -n ios-sleep             -c "${BASE}/ios-sleep"
tmux new-window -t eco -n ios-workouts          -c "${BASE}/ios-workouts"
tmux new-window -t eco -n ios-nutrition         -c "${BASE}/ios-nutrition"

# Backends + contracts
tmux new-window -t eco -n brain-platform        -c "${BASE}/brain-platform"
tmux new-window -t eco -n convex-ingestion      -c "${BASE}/convex-ingestion-store"
tmux new-window -t eco -n social-backend        -c "${BASE}/social-backend"
tmux new-window -t eco -n suite-contracts       -c "${BASE}/suite-contracts"

# RAG window (optional)
tmux new-window -t eco -n rag                   -c "${RAG_DIR}"

tmux select-window -t eco:ios-dashboard
tmux attach -t eco
