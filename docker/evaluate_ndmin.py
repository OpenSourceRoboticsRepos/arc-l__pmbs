"""Run the upstream evaluate.py unchanged, but make np.loadtxt keep its dimensions.

evaluate.py calls len() on the loaded planning-time log, which is a 0-d array when a run
folder holds a single trial (or a single action), and indexes executed-action logs as 2-D.
"""
import runpy
import sys

import numpy as np

_loadtxt = np.loadtxt


def _loadtxt_ndmin(fname, *args, **kwargs):
    kwargs.setdefault("ndmin", 2 if "executed-action" in str(fname) else 1)
    return _loadtxt(fname, *args, **kwargs)


np.loadtxt = _loadtxt_ndmin
sys.argv[0] = "evaluate.py"
runpy.run_path("evaluate.py", run_name="__main__")
