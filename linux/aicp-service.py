#!/usr/bin/env python3
"""Starts the AI Controller Pro listener (normally via systemd --user)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from aicp.service import main  # noqa: E402

main()
