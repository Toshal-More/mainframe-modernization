# Loan EMI API: a COBOL program behind a REST interface

A small modernization project: an existing COBOL business program (loan EMI calculation) is
left untouched and exposed as a modern **REST API** using Python and FastAPI, then packaged
in **Docker** so it runs the same way on any machine.

New applications call a JSON endpoint. They never see the COBOL program, its fixed-length
records or its return codes.

```
POST /loan/emi
{"principal": "500000", "annual_rate": "8.5", "tenure_months": 240}

200 OK
{"emi": "4339.12", "total_interest": "541388.80", "total_payable": "1041388.80", "warning": null}
```

---

## Why this project exists

Rewriting working legacy logic is risky and expensive. A common alternative in mainframe
modernization is to **encapsulate** it: keep the proven program as it is and put a modern
interface in front of it. Of the "5 R's" of modernization (rehost, replatform, refactor,
rearchitect, replace), this project follows the encapsulate idea.

On the mainframe, products such as IBM z/OS Connect play a similar role for CICS and batch
programs. This project is a small, open version of the same pattern, built to learn how the
pieces fit together: the data contract, the call into the legacy program, and the
error handling around it.

---

## Architecture

```
 Client (browser, app, curl)
        |  HTTP + JSON
        v
 +------------------------------+
 |  FastAPI          main.py    |   validates input (Pydantic), returns JSON
 +------------------------------+
        |  Python function call
        v
 +------------------------------+
 |  Bridge     cobol_bridge.py  |   builds the 24-character record, runs COBOL,
 +------------------------------+   checks the return code, parses the 51-character record
        |  stdin / stdout (bytes)
        v
 +------------------------------+
 |  COBOL (GnuCOBOL)            |   validates, calculates, sets RETURN-CODE
 |  Cobol_src/loan_emi_cal.cbl  |
 +------------------------------+
```

Everything above runs inside one Linux container when you use Docker.

---

## The interface contract

The COBOL program reads one fixed-length record from stdin and writes one to stdout.
All fields are unsigned `DISPLAY` numbers with an implied decimal point (`V`).

**Request record** (24 characters)

| Field | PIC | Length | Meaning |
|---|---|---|---|
| `REQ-PRINCIPAL` | `9(12)V99` | 14 | Loan amount |
| `REQ-ANNUAL-RATE` | `9(3)V999` | 6 | Annual interest rate in percent |
| `REQ-TENURE-MONTHS` | `9(4)` | 4 | Number of monthly instalments |

Example: 5,00,000 at 8.5% for 240 months is `000000500000000085000240`.

**Response record** (51 characters)

| Field | PIC | Length | Meaning |
|---|---|---|---|
| `RESP-EMI` | `9(15)V99` | 17 | Monthly instalment |
| `RESP-TOTAL-INTEREST` | `9(15)V99` | 17 | Total interest paid |
| `RESP-TOTAL-PAYABLE` | `9(15)V99` | 17 | Total amount paid |

**COBOL return codes**

| RC | Meaning |
|---|---|
| 00 | Success |
| 04 | Warning: the rate is 0%, the loan is interest-free (result is still valid) |
| 08 | Invalid input (not numeric, zero principal or tenure, tenure above 600, rate above 50) |
| 12 | Bad record (empty input or wrong record length) |
| 16 | Calculation overflow (`ON SIZE ERROR`) |

On any error the program still writes a record of zeros. The Python bridge never reads it
when the return code is 8 or higher.

**Calculation**

- `EMI = P * r * (1 + r)^n / ((1 + r)^n - 1)`, where `r = annual rate / 12 / 100`.
- For a 0% rate, `EMI = P / n`.
- The EMI is rounded **once**, half-up to 2 decimals (the same as Excel's `ROUND(x, 2)`).
- `Total payable = rounded EMI * n`, and `Total interest = total payable - principal`.
  If rounding makes the interest slightly negative (for example 100.00 over 3 months at 0%
  gives 99.99 payable), it is set to 0.

---

## Project structure

```
.
├── main.py                  FastAPI app: request and response models, /loan/emi endpoint
├── cobol_bridge.py          Python <-> COBOL bridge (build record, run, parse)
├── Cobol_src/
│   └── loan_emi_cal.cbl     The COBOL program
├── requirements.txt         Python dependencies
├── Dockerfile               Builds the image (Python + GnuCOBOL + compiled program)
├── .dockerignore
└── README.md
```

---

## Run it with Docker (recommended)

Needs Docker Desktop, or Docker Engine, running.

```bash
docker build -t emi-api .
docker run -p 8000:8000 emi-api
```

Open <http://127.0.0.1:8000/docs> to try the API in the browser.

The image compiles the COBOL source itself with GnuCOBOL, so nothing else needs to be
installed. The bridge finds the program through the `COBOL_CMD` environment variable, which
the Dockerfile sets.

---

## Run it locally (Windows with WSL)

Python runs on Windows and the COBOL program runs in Ubuntu on WSL, so the bridge calls it
through `wsl`.

1. Install GnuCOBOL in Ubuntu: `sudo apt install gnucobol`
2. Compile the program (from the project folder):
   ```bash
   wsl cobc -x -fixed -o Cobol_src/loan_emi_cal Cobol_src/loan_emi_cal.cbl
   ```
3. Create a virtual environment and install the dependencies:
   ```bash
   python -m venv venv
   venv\Scripts\activate
   pip install -r requirements.txt
   ```
4. Start the API:
   ```bash
   uvicorn main:app --reload
   ```
5. Open <http://127.0.0.1:8000/docs>.

If `COBOL_CMD` is not set, the bridge uses `wsl ./Cobol_src/loan_emi_cal`.

---

## Example calls

**curl** (Linux, macOS, WSL, Git Bash)

```bash
curl -X POST http://127.0.0.1:8000/loan/emi \
  -H "Content-Type: application/json" \
  -d '{"principal": "500000", "annual_rate": "8.5", "tenure_months": 240}'
```

**PowerShell**

```powershell
Invoke-RestMethod -Method Post -Uri http://127.0.0.1:8000/loan/emi `
  -ContentType "application/json" `
  -Body '{"principal": "500000", "annual_rate": "8.5", "tenure_months": 240}'
```

**Response**

```json
{
  "emi": "4339.12",
  "total_interest": "541388.80",
  "total_payable": "1041388.80",
  "warning": null
}
```

Amounts are returned as **strings** on purpose. JSON numbers are often read as floating point
by clients, which can lose precision on money.

**Checked results**

| Principal | Rate | Months | EMI | Total interest | Total payable |
|---|---|---|---|---|---|
| 5,00,000 | 8.5% | 240 | 4339.12 | 541388.80 | 1041388.80 |
| 10,00,000 | 7.25% | 360 | 6821.76 | 1455833.60 | 2455833.60 |
| 2,50,000 | 12% | 60 | 5561.11 | 83666.60 | 333666.60 |
| 100 | 0% | 3 | 33.33 | 0.00 | 99.99 (warning returned) |

These were compared against an independent calculation in Python's `Decimal` type.

*Add a screenshot of the `/docs` page here.*

---

## Design decisions

- **`Decimal`, never `float`.** Money is exact end to end: the request model, the record
  builder and the response parser all use `Decimal`.
- **Rounding happens once.** COBOL keeps 18 decimal places in intermediate COMP-3 fields and
  rounds only the final EMI, so results match a spreadsheet to the paisa.
- **Records are text, not numbers.** The 24-character request is built as a zero-padded
  string. Converting it to an integer would drop the leading zeros and shift every field.
- **Input is sent as bytes.** On Windows, text mode turns `\n` into `\r\n`, which made the
  record 25 characters long and was rejected. Sending bytes avoids it.
- **Two layers of validation.** Pydantic rejects bad requests with a clear 422 before COBOL
  runs. The COBOL program enforces the same rules again, so it stays safe if it is ever
  called by something else.
- **Strict record length.** The COBOL program rejects anything that is not exactly 24
  characters instead of guessing.
- **Only RC 0 and 4 count as success.** Any other return code, a timeout or a missing
  program is treated as a failure.
- **Plain `def` endpoint.** The bridge blocks while it waits for the subprocess, so FastAPI
  runs the endpoint in its thread pool.
- **The COBOL command is configurable** through `COBOL_CMD`, so the same code runs on a
  laptop (through WSL) and in a container (direct call).

---

## Limitations and next steps

This is a learning project. Known gaps, in the order I plan to address them:

- **COBOL failures are not mapped to HTTP status codes yet.** Pydantic catches bad input
  first (422), but if the COBOL program itself fails, the API currently returns a plain 500.
  The plan is to map RC 8 and 16 to 4xx, RC 12 and a missing program to 500, and a timeout to 504.
- **No automated tests yet.** All checks so far were done through the `/docs` page. The plan is a
  pytest suite covering the record builder, the parser, the bridge and the endpoint.
- **The limits (rate up to 50%, tenure up to 600 months) are my choice,** to keep results
  inside the output fields. They are constants in the COBOL program and the Pydantic model.
- **Last-instalment adjustment.** Real lenders adjust the final instalment so the total
  matches exactly. This version multiplies the rounded EMI instead.
- **Amortization schedule.** A second endpoint that returns the month-by-month schedule
  would show how a COBOL `OCCURS` table maps to a JSON array.

---

## Tech stack

COBOL (GnuCOBOL 3.x), Python 3.11, FastAPI, Pydantic, Uvicorn, Docker.

## Author

Toshal. Mainframe developer working on mainframe modernization.
