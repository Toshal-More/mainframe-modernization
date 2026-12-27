import os, shlex
from decimal import Decimal
import subprocess

COBOL_CMD = shlex.split(os.environ.get("COBOL_CMD", "wsl ./Cobol_src/loan_emi_cal"))

int_digits_principal = 12
dec_digits_principal = 2

int_digits_annual = 3
dec_digits_annual = 3


def build_request(principal, annual_rate, tenure_months) -> str:

    def principal_to_pic9(principal, int_digits_principal, dec_digits):
        print(f"Principal: {principal}, Int Digits: {int_digits_principal}, Dec Digits: {dec_digits_principal}")
        scaled = int(Decimal(str(principal)) * (10 ** dec_digits_principal))
        principal = f"{scaled:0{int_digits_principal + dec_digits_principal}d}" 
        print(principal) 
        return principal

    def annual_rate_to_pic9(annual_rate, int_digits_annual, dec_digits_annual):
            print(f"Annual Rate: {annual_rate}, Int Digits: {int_digits_annual}, Dec Digits: {dec_digits_annual}")
            scaled = int(Decimal(str(annual_rate)) * (10 ** dec_digits_annual))
            annual_rate = f"{scaled:0{int_digits_annual + dec_digits_annual}d}"
            print(annual_rate)
            return annual_rate

    def to_pic9_4(tenure_months):
        print(f"Tenure Months: {tenure_months}")
        scaled = int(Decimal(str(tenure_months)))
        tenure_month = f"{scaled:04d}"
        print(tenure_month)
        return tenure_month

    principal1 = principal_to_pic9(principal, int_digits_principal, dec_digits_principal)
    annual_rate1 = annual_rate_to_pic9(annual_rate, int_digits_annual, dec_digits_annual)
    month = to_pic9_4(tenure_months)

    request = principal1 + annual_rate1 + month
    print(f"Request: {request}")
    return request

'''
req = build_request(67000.05, 0.05, 60)
print(req)
'''


def parse_response(text: str) -> dict:
    text = text.strip("\r\n")
    if len(text) != 51:
        raise ValueError(f"Invalid response length: {len(text)}")

    emi = text[0:17]
    total_interest = text[17:34]
    total_payment = text[34:51]

    EMI = Decimal(emi).scaleb(-2)
    Total_Interest = Decimal(total_interest).scaleb(-2)
    Total_Payment = Decimal(total_payment).scaleb(-2)

    
    print(f"EMI: {EMI}, Total Interest: {Total_Interest}, Total Payment: {Total_Payment}")

    return {
        "emi": Decimal(EMI),
        "total_interest": Decimal(Total_Interest),
        "total_payable": Decimal(Total_Payment)
            }

'''
parse_response('000000000004339120000000005413888000000000104138880')
'''

def calculate_emi(principal, annual_rate, tenure_months) -> dict:
    Request = build_request(principal,annual_rate,tenure_months)
    data = (Request + "\n").encode("ascii")

    print(f"Request: {Request}")
    print(f"Data: {data}")


    # 2. Run the COBOL program
    result = subprocess.run(
             COBOL_CMD,
            input=data,
            capture_output=True,
            timeout=10
        )
    print(f"Result: {result}")


    # 3. Parse the output       
    message = result.stderr.decode("ascii")
    print(f"Message: {message}")
    print(f"Result stderr: {result.stderr}")


    if result.returncode not in [0, 4]:
        raise RuntimeError(f"COBOL program failed with return code {result.returncode}: {message}")

    # 4. Parse the response record
    print(f"Result stdout: {result.stdout}")
    values = parse_response(result.stdout.decode("ascii"))
    values["warning"] = message if result.returncode == 4 else None
    print(f"Values: {values}")
    print(f"Result stdout: {result.stdout}")
    return values
    


'''
calculate_emi(100, 0, 601)
'''
