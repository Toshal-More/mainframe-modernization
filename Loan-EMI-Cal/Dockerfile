FROM python:3.11-slim

WORKDIR /app

RUN apt-get update \
    && apt-get install -y --no-install-recommends gnucobol3 gcc libc6-dev \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY main.py cobol_bridge.py ./
COPY Cobol_src/loan_emi_cal.cbl Cobol_src/loan_emi_cal.cbl

RUN cobc -x -fixed -o Cobol_src/loan_emi_cal Cobol_src/loan_emi_cal.cbl

ENV COBOL_CMD=./Cobol_src/loan_emi_cal

EXPOSE 8000
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]