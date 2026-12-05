
# Infrastructure Agent Instructions

## Purpose

This directory contains infrastructure scripts and utilities for
building, configuring, testing, benchmarking, and maintaining the project.

Supported languages:
- Bash (.sh)
- Windows Batch (.bat, .cmd)
- Python (.py)
- C++ (.cpp, .hpp)

Keep scripts simple, readable, reusable, and maintainable.
Prefer existing tools and standard libraries over new dependencies.

## General Coding Guidelines

- Follow the existing project structure and naming conventions.
- Use descriptive names for files, functions, variables, and arguments.
- Separate code into logical sections with clear responsibilities.
- Add brief comments describing the purpose of each section.
- Comment non-obvious logic and important implementation decisions.
- Avoid excessive comments that merely repeat the code.
- Keep functions small and focused on a single responsibility.
- Avoid hardcoded absolute paths, credentials, and machine-specific settings.
- Use relative paths or configurable environment variables.
- Validate inputs and report meaningful error messages.
- Return nonzero exit codes when operations fail.
- Do not introduce unnecessary complexity or dependencies.

## File Structure and Documentation

Each script should follow this organization when applicable:

1. File header describing its purpose
2. Dependencies and imports
3. Configuration and constants
4. Helper functions
5. Main implementation
6. Entry point and error handling

Use a short separator comment between major sections.

### Bash

Use a header such as:

```bash
#!/usr/bin/env bash
# =============================================================================
# File: build_project.sh
# Description: Configure and build the project.
# Usage: ./build_project.sh [options]
# =============================================================================
```

Guidelines:
- Use `set -euo pipefail` for scripts written for Bash, when appropriate.
- Quote variable expansions to prevent unwanted splitting.
- Use `[[ ... ]]` for Bash conditionals.
- Prefer functions for reusable operations.
- Check required commands before execution.
- Resolve paths relative to the script directory.
- Use `mktemp` and `trap` for temporary resources and cleanup.
- Use ShellCheck when available.
- Do not use destructive commands without validating their targets.

### Windows Batch

Use a header such as:

```bat
@echo off
REM ============================================================================
REM File: build_project.bat
REM Description: Configure and build the project on Windows.
REM Usage: build_project.bat [options]
REM ============================================================================
```

Guidelines:
- Use `setlocal` to isolate environment changes.
- Quote paths and variables appropriately.
- Use `%~dp0` to locate the script directory.
- Check `%ERRORLEVEL%` or use appropriate error handling.
- Use `exit /b 1` for failures.
- Separate reusable operations into labeled subroutines when useful.
- Be careful with delayed expansion and special characters.
- Avoid Unix-specific commands unless the required environment is documented.

### Python

Follow PEP 8 and use type hints where practical.

Use module-level docstrings:

```python
"""
File: benchmark.py
Description: Automate application execution and collect timing results.
"""
```

Guidelines:
- Use `argparse` for command-line arguments.
- Use `pathlib` for filesystem paths.
- Use `logging` for informational and diagnostic messages.
- Use `subprocess.run()` with argument lists.
- Avoid `shell=True` unless necessary and justified.
- Validate external commands and their return codes.
- Use functions rather than large top-level scripts.
- Use `if __name__ == "__main__":` for executable scripts.
- Use context managers for files and temporary resources.
- Prefer standard-library functionality when practical.

### C++

Use Doxygen documentation for all C++ source and header files.

File header example:

```cpp
/**
 * @file benchmark_runner.cpp
 * @brief Utility for executing and timing project benchmarks.
 *
 * @details
 * Provides command-line infrastructure for launching benchmark
 * applications and collecting execution results.
 */
```

Function documentation example:

```cpp
/**
 * @brief Execute a benchmark command.
 *
 * @param command Command or executable to run.
 * @return Process exit status.
 */
int run_benchmark(const std::string& command);
```

Guidelines:
- Document public classes, functions, and interfaces using Doxygen.
- Use `@brief`, `@param`, and `@return` where applicable.
- Use `@details` for non-obvious behavior or important constraints.
- Group related code into clearly separated sections.
- Add short comments describing each major code block.
- Prefer RAII and standard-library containers.
- Use `const` and references appropriately.
- Avoid raw memory management unless necessary.
- Handle errors and resource cleanup explicitly.
- Keep infrastructure utilities separate from algorithm implementations.

## Build and Execution

- Ensure scripts work when launched from outside their own directory.
- Do not assume the current working directory is the repository root.
- Do not silently overwrite user data or existing output files.
- Keep generated artifacts in designated build or output directories.
- Provide clear build, run, and cleanup commands.
- Support configurable compiler paths and build options when needed.
- Keep platform-specific behavior isolated.

## Testing and Validation

Before considering changes complete:

1. Check script syntax where appropriate.
2. Verify command-line argument handling.
3. Test normal execution and expected failure conditions.
4. Verify paths containing spaces are handled correctly.
5. Check that errors produce useful diagnostic messages.
6. Ensure generated files are placed in the correct directories.
7. Confirm cleanup commands do not delete unrelated files.

Do not claim that a script was tested unless it was actually executed.

## Agent Development Workflow

When modifying infrastructure code:

1. Inspect existing scripts and project conventions.
2. Identify the requested behavior and affected files.
3. Make minimal, focused changes.
4. Preserve existing command-line interfaces where possible.
5. Add or update documentation and brief section comments.
6. Run available syntax checks and relevant tests.
7. Summarize the changes, validation results, and limitations.

Do not modify unrelated files or introduce new build dependencies
without a clear technical reason.

## Project-Specific Requirements

- Support reproducible CPU and CUDA benchmark execution.
- Keep compilation, benchmark execution, and result analysis separate.
- Allow benchmark parameters to be configured from the command line.
- Record relevant test parameters with performance results.
- Do not mix build/setup scripts with Sobel algorithm implementations.
- Ensure benchmark automation reports failures rather than hiding them.
- Preserve raw measurement data for subsequent analysis.
