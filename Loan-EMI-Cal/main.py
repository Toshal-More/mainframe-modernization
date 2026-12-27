
from decimal import Decimal
from typing import Optional

from fastapi import FastAPI, Request
from pydantic import BaseModel, Field
from starlette.responses import JSONResponse

from cobol_bridge import calculate_emi

app = FastAPI(title="Loan EMI API")



# ---- Request layout (the Python version of EMIREQ.cpy) ----
class EmiRequest(BaseModel):
    principal: Decimal = Field(gt=0, max_digits=14, decimal_places=2,
                               description="Loan amount, PIC 9(12)V99")
    annual_rate: Decimal = Field(ge=0, le=50, decimal_places=3,
                                 description="Annual interest rate %, PIC 9(3)V999")
    tenure_months: int = Field(gt=0, le=600,
                               description="Tenure in months, PIC 9(4)")


# ---- Response layout (the Python version of EMIRESP.cpy) ----
class EmiResponse(BaseModel):
    emi: Decimal
    total_interest: Decimal
    total_payable: Decimal
    warning: Optional[str] = None

# ---- COBOL return code -> HTTP status code ----
STATUS_MAP = {
    8: 422,    # COBOL rejected the input values (caller's fault)
    12: 500,   # bad record: our bridge built a wrong record (our bug)
    16: 422,   # calculation overflow: inputs too large for the result fields
    -1: 500,   # COBOL program not found (server problem)
    -2: 504,   # COBOL program timed out (gateway timeout)
}



@app.get("/")
def home():
    return {"message": "EMI API is up"}

@app.post("/loan/emi", response_model=EmiResponse)
def loan_emi(req: EmiRequest):
    return calculate_emi(req.principal, req.annual_rate, req.tenure_months)
