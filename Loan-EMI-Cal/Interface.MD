# COBOL–Python EMI Calculator Interface

## 1. Transport Method

### A. Command-line Arguments
Python starts the COBOL executable and passes loan details as command-line arguments. COBOL reads these values using `ACCEPT FROM ARGUMENT-VALUE`.

- **Advantage:** Simple way to pass a small number of inputs.
- **Disadvantage:** Subject to operating-system and runtime argument-length limits.

### B. stdin / stdout
Python sends loan details through standard input (stdin). COBOL reads the values using `ACCEPT` and returns the calculated EMI results through standard output (stdout) using `DISPLAY`.

- **Advantage:** Simple communication without creating temporary files.
- **Disadvantage:** Input and output formats must be clearly defined. Debug messages must not mix with calculation results.

### C. Files
Python writes loan details into an input file, which COBOL reads and processes. COBOL writes the calculation results into an output file, which Python reads.

- **Advantage:** Easy to inspect files and troubleshoot errors.
- **Disadvantage:** Requires file management and cleanup. Concurrent requests can overwrite each other's files unless unique filenames or request IDs are used.

### D. Shared Library (CALL)
COBOL is compiled into a shared library, which Python can invoke using `ctypes` or another compatible foreign-function interface.

- **Advantage:** Direct function-level communication without starting a separate process for every call.
- **Disadvantage:** Requires additional compilation, data-type mapping and memory-management knowledge.

## 2. Selected Transport Method

**Selected: stdin / stdout**

For Version 1, stdin/stdout is selected because it is simple to implement, avoids temporary-file management and provides a straightforward way for Python and COBOL to exchange loan details and calculation results.

## 3. Data Exchange Contract

- Request: EMIREQ.cpy (24 bytes).
- Response: EMIRESP.cpy (157 bytes).
- Numeric fields use DISPLAY representation.
- Principal and monetary outputs use two implied decimal places.
- Annual interest rate uses three implied decimal places.
- Both programs must follow the agreed field layout, encoding and validation rules.