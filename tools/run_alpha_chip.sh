#!/usr/bin/env bash
#
# run_alpha_chip.sh - Convenience script to bootstrap a local Python
# environment and execute a lightweight smoke test for the AlphaChip
# circuit_training repository.
#
# Usage:
#   ./tools/run_alpha_chip.sh
#
# Optional environment variables:
#   PYTHON_BIN  - Python interpreter to use (default: python3)
#   VENV_DIR    - Virtual environment directory (default: <repo>/.venv_alphachip)
#   TEST_TARGET - Pytest target to execute (default: circuit_training/grouping/grouping_test.py)
#
# The script mirrors the high-level installation guidance documented in the
# README while providing inline commentary for each step. It performs three
# main tasks:
#   1. Validates that we are running on a supported Linux host with Python >= 3.9.
#   2. Creates/updates an isolated virtual environment and installs the Python
#      dependencies needed to exercise the open-source training stack.
#   3. Runs a fast unit test as a smoke-check to confirm that the installation
#      succeeded and that the placement tooling can be imported.
#
# The heavier DREAMPlace and placement-cost binaries described in the README are
# intentionally left to the user, because they are platform-specific downloads
# that can take several minutes. AlphaChip's reinforcement-learning loop can run
# with the pure-Python pieces alone for unit testing.

set -euo pipefail

# Colorized logging helper for better readability.
log() {
  local level="$1"; shift
  printf '\e[1;34m[AlphaChip][%s]\e[0m %s\n' "$level" "$*"
}

# Resolve repository root (script lives in tools/).
REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
PYTHON_BIN=${PYTHON_BIN:-python3}
VENV_DIR=${VENV_DIR:-"${REPO_ROOT}/.venv_alphachip"}
TEST_TARGET=${TEST_TARGET:-circuit_training/grouping/grouping_test.py}

log INFO "Repository root: ${REPO_ROOT}"

if [[ "$(uname -s)" != "Linux" ]]; then
  log ERROR "AlphaChip officially supports Linux hosts (see README)."
  exit 1
fi

if ! command -v "${PYTHON_BIN}" >/dev/null 2>&1; then
  log ERROR "Python interpreter '${PYTHON_BIN}' not found. Override with PYTHON_BIN."
  exit 1
fi

# Extract the interpreter's major.minor version and assert Python >= 3.9.
PY_VERSION=$("${PYTHON_BIN}" - <<'PY'
import sys
print(f"{sys.version_info.major}.{sys.version_info.minor}")
PY
)
log INFO "Using ${PYTHON_BIN} (version ${PY_VERSION})."

PY_MAJOR=${PY_VERSION%%.*}
PY_MINOR=${PY_VERSION#*.}
if (( PY_MAJOR < 3 )) || { (( PY_MAJOR == 3 )) && (( PY_MINOR < 9 )); }; then
  log ERROR "Python >= 3.9 is required. Found ${PY_VERSION}."
  exit 1
fi

# Create the virtual environment if it does not already exist.
if [[ ! -d "${VENV_DIR}" ]]; then
  log INFO "Creating virtual environment at ${VENV_DIR}."
  "${PYTHON_BIN}" -m venv "${VENV_DIR}"
else
  log INFO "Reusing existing virtual environment at ${VENV_DIR}."
fi

# shellcheck disable=SC1090  # dynamic path constructed above.
source "${VENV_DIR}/bin/activate"
trap 'deactivate >/dev/null 2>&1 || true' EXIT

log INFO "Upgrading pip/setuptools/wheel inside the virtual environment."
pip install --upgrade pip setuptools wheel

log INFO "Installing circuit_training package in editable mode."
pip install --upgrade "${REPO_ROOT}"/.

log INFO "Installing auxiliary runtime dependencies (TensorFlow agent stack, pytest, gin)."
pip install --upgrade tf-keras gin-config absl-py pytest

# TensorFlow 2.x + tf-keras expect the legacy Keras behavior when working with
# tf-agents; README recommends exporting TF_USE_LEGACY_KERAS=1.
export TF_USE_LEGACY_KERAS=1
log INFO "Set TF_USE_LEGACY_KERAS=1 for compatibility with tf-agents."

# Run a fast unit test as a smoke check. Users can override TEST_TARGET to run
# broader suites (for example, 'pytest circuit_training/environment').
log INFO "Running smoke test: pytest ${TEST_TARGET}"
pytest "${TEST_TARGET}"

log INFO "AlphaChip environment setup complete. Logs and virtualenv stored under ${VENV_DIR}."
