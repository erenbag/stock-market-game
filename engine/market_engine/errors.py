"""Errors shared between the command line and the modules it calls."""


class UsageError(Exception):
    """Bad arguments or environment (exit 2)."""


class StateError(ValueError):
    """The saved state, its key or its news model schedule is unusable (exit 3)."""
