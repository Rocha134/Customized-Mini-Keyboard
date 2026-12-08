#!/usr/bin/env python3
"""Opens the AI Controller Pro configuration app."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from aicp.gui import main  # noqa: E402

sys.exit(main())
