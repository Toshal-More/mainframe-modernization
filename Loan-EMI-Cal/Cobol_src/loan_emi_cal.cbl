      *================================================================*
      * PROGRAM   : EMICALC                                            *
      * PURPOSE   : CALCULATE LOAN EMI, TOTAL INTEREST, TOTAL PAYABLE  *
      *                                                                *
      * INTERFACE : READS ONE 24-BYTE EMIREQ RECORD FROM STDIN         *
      *             WRITES ONE 51-BYTE EMIRESP RECORD TO STDOUT        *
      *             WRITES ERROR/WARNING TEXT TO STDERR (SYSERR)       *
      *                                                                *
      * FORMULA   : EMI = P * R * (1+R)**N / ((1+R)**N - 1)            *
      *             R = ANNUAL RATE / 12 / 100   (MONTHLY RATE)        *
      *             N = TENURE IN MONTHS                               *
      *             IF RATE = 0  ->  EMI = P / N                       *
      *                                                                *
      * RETURN CODES                                                   *
      *   00  SUCCESS                                                  *
      *   04  WARNING  - RATE IS ZERO (INTEREST-FREE), RESULT VALID    *
      *   08  INVALID INPUT - FIELD NON-NUMERIC OR OUT OF RANGE        *
      *   12  BAD RECORD    - MISSING INPUT OR WRONG RECORD LENGTH     *
      *   16  CALC ERROR    - SIZE ERROR / OVERFLOW IN CALCULATION     *
      *================================================================*
       IDENTIFICATION DIVISION.
       PROGRAM-ID. EMICALC.

       DATA DIVISION.
       WORKING-STORAGE SECTION.

      *---------------------------------------------------------------*
      * REQUEST RECORD  (LRECL = 24)  - FORMERLY COPYBOOK EMIREQ      *
      *---------------------------------------------------------------*
       01  EMI-REQUEST.
           05  REQ-PRINCIPAL           PIC 9(12)V99.
           05  REQ-ANNUAL-RATE         PIC 9(3)V999.
           05  REQ-TENURE-MONTHS       PIC 9(4).

      *---------------------------------------------------------------*
      * RESPONSE RECORD (LRECL = 51)  - FORMERLY COPYBOOK EMIRESP     *
      *---------------------------------------------------------------*
       01  EMI-RESPONSE.
           05  RESP-EMI                PIC 9(15)V99.
           05  RESP-TOTAL-INTEREST     PIC 9(15)V99.
           05  RESP-TOTAL-PAYABLE      PIC 9(15)V99.

      *---------------------------------------------------------------*
      * INPUT BUFFER - LARGER THAN THE RECORD SO WE CAN DETECT A      *
      * RECORD THAT IS TOO LONG                                       *
      *---------------------------------------------------------------*
       01  WS-INPUT-BUFFER             PIC X(100)  VALUE SPACES.
       01  WS-INPUT-LENGTH             PIC 9(4)    COMP VALUE 0.
       01  WS-EXPECTED-LENGTH          PIC 9(4)    COMP VALUE 24.
       01  WS-LENGTH-DISPLAY           PIC ZZZ9.

      *---------------------------------------------------------------*
      * BUSINESS LIMITS (VALIDATION RULES)                            *
      *---------------------------------------------------------------*
       01  WS-LIMITS.
           05  WS-MAX-RATE             PIC 9(3)V999 VALUE 50.000.
           05  WS-MAX-TENURE           PIC 9(4)     VALUE 600.

      *---------------------------------------------------------------*
      * HIGH-PRECISION INTERMEDIATE FIELDS (COMP-3, 31 DIGITS MAX)    *
      * EXTRA DECIMALS AVOID ROUNDING DRIFT BEFORE THE FINAL ROUNDED  *
      *---------------------------------------------------------------*
       01  WS-CALC-FIELDS.
           05  WS-MONTHLY-RATE    PIC 9(1)V9(18)        COMP-3.
           05  WS-ONE-PLUS-R      PIC 9(1)V9(18)        COMP-3.
           05  WS-POWER-FACTOR    PIC 9(13)V9(18)       COMP-3.
           05  WS-EMI-EXACT       PIC 9(15)V9(10)       COMP-3.
           05  WS-EMI-ROUNDED     PIC 9(15)V99          COMP-3.
           05  WS-TOTAL-PAYABLE   PIC 9(15)V99          COMP-3.
           05  WS-TOTAL-INTEREST  PIC S9(15)V99         COMP-3.

       01  WS-RC                       PIC 9(2)    VALUE 0.
       01  WS-ERROR-MSG                PIC X(80)   VALUE SPACES.

       PROCEDURE DIVISION.
      *================================================================*
       0000-MAINLINE.
      *================================================================*
           PERFORM 1000-INITIALIZE
           PERFORM 2000-READ-REQUEST

           IF WS-RC = 0
               PERFORM 3000-VALIDATE-INPUT
           END-IF

           IF WS-RC < 8
               PERFORM 4000-CALCULATE-EMI
           END-IF

           PERFORM 9000-WRITE-RESPONSE
           MOVE WS-RC TO RETURN-CODE
           STOP RUN.

      *================================================================*
       1000-INITIALIZE.
      *================================================================*
           INITIALIZE EMI-REQUEST
                      EMI-RESPONSE
                      WS-CALC-FIELDS
           MOVE 0      TO WS-RC
           MOVE SPACES TO WS-ERROR-MSG.

      *================================================================*
       2000-READ-REQUEST.
      *  READ ONE LINE FROM STDIN AND CHECK THE RECORD LENGTH          *
      *================================================================*
           ACCEPT WS-INPUT-BUFFER

           IF WS-INPUT-BUFFER = SPACES
               MOVE 12 TO WS-RC
               MOVE 'NO INPUT RECORD RECEIVED' TO WS-ERROR-MSG
           ELSE
               MOVE FUNCTION STORED-CHAR-LENGTH(WS-INPUT-BUFFER)
                 TO WS-INPUT-LENGTH
               IF WS-INPUT-LENGTH NOT = WS-EXPECTED-LENGTH
                   MOVE 12 TO WS-RC
                   MOVE WS-INPUT-LENGTH TO WS-LENGTH-DISPLAY
                   STRING 'INVALID RECORD LENGTH - EXPECTED 24, GOT '
                          FUNCTION TRIM(WS-LENGTH-DISPLAY)
                          DELIMITED BY SIZE INTO WS-ERROR-MSG
                   END-STRING
               ELSE
                   MOVE WS-INPUT-BUFFER(1:24) TO EMI-REQUEST
               END-IF
           END-IF.

      *================================================================*
       3000-VALIDATE-INPUT.
      *  NUMERIC CHECKS FIRST, THEN RANGE CHECKS                       *
      *================================================================*
           EVALUATE TRUE
               WHEN REQ-PRINCIPAL     NOT NUMERIC
                   MOVE 8 TO WS-RC
                   MOVE 'PRINCIPAL IS NOT NUMERIC' TO WS-ERROR-MSG
               WHEN REQ-ANNUAL-RATE   NOT NUMERIC
                   MOVE 8 TO WS-RC
                   MOVE 'ANNUAL RATE IS NOT NUMERIC' TO WS-ERROR-MSG
               WHEN REQ-TENURE-MONTHS NOT NUMERIC
                   MOVE 8 TO WS-RC
                   MOVE 'TENURE IS NOT NUMERIC' TO WS-ERROR-MSG
               WHEN REQ-PRINCIPAL = ZERO
                   MOVE 8 TO WS-RC
                   MOVE 'PRINCIPAL MUST BE GREATER THAN ZERO'
                     TO WS-ERROR-MSG
               WHEN REQ-TENURE-MONTHS = ZERO
                   MOVE 8 TO WS-RC
                   MOVE 'TENURE MUST BE GREATER THAN ZERO'
                     TO WS-ERROR-MSG
               WHEN REQ-TENURE-MONTHS > WS-MAX-TENURE
                   MOVE 8 TO WS-RC
                   MOVE 'TENURE EXCEEDS MAXIMUM OF 600 MONTHS'
                     TO WS-ERROR-MSG
               WHEN REQ-ANNUAL-RATE > WS-MAX-RATE
                   MOVE 8 TO WS-RC
                   MOVE 'ANNUAL RATE EXCEEDS MAXIMUM OF 50.000 PCT'
                     TO WS-ERROR-MSG
               WHEN REQ-ANNUAL-RATE = ZERO
                   MOVE 4 TO WS-RC
                   MOVE 'WARNING - ZERO INTEREST RATE' TO WS-ERROR-MSG
               WHEN OTHER
                   CONTINUE
           END-EVALUATE.

      *================================================================*
       4000-CALCULATE-EMI.
      *================================================================*
           IF REQ-ANNUAL-RATE = ZERO
               PERFORM 4100-CALC-ZERO-RATE
           ELSE
               PERFORM 4200-CALC-STANDARD
           END-IF

           IF WS-RC < 16
               PERFORM 4300-CALC-TOTALS
           END-IF.

      *================================================================*
       4100-CALC-ZERO-RATE.
      *  INTEREST-FREE LOAN : EMI = P / N                              *
      *================================================================*
           COMPUTE WS-EMI-EXACT =
                   REQ-PRINCIPAL / REQ-TENURE-MONTHS
               ON SIZE ERROR
                   PERFORM 8000-SIZE-ERROR
           END-COMPUTE.

      *================================================================*
       4200-CALC-STANDARD.
      *  EMI = P * R * (1+R)**N / ((1+R)**N - 1)                       *
      *  EACH STEP IS KEPT IN A HIGH-PRECISION FIELD; ROUNDING TO      *
      *  PAISA HAPPENS ONLY ONCE, AT THE END (SEE 4300).               *
      *================================================================*
           COMPUTE WS-MONTHLY-RATE =
                   REQ-ANNUAL-RATE / 1200
               ON SIZE ERROR
                   PERFORM 8000-SIZE-ERROR
           END-COMPUTE

           IF WS-RC < 16
               COMPUTE WS-ONE-PLUS-R = 1 + WS-MONTHLY-RATE
               COMPUTE WS-POWER-FACTOR =
                       WS-ONE-PLUS-R ** REQ-TENURE-MONTHS
                   ON SIZE ERROR
                       PERFORM 8000-SIZE-ERROR
               END-COMPUTE
           END-IF

           IF WS-RC < 16
               COMPUTE WS-EMI-EXACT =
                       REQ-PRINCIPAL * WS-MONTHLY-RATE
                     * WS-POWER-FACTOR
                     / (WS-POWER-FACTOR - 1)
                   ON SIZE ERROR
                       PERFORM 8000-SIZE-ERROR
               END-COMPUTE
           END-IF.

      *================================================================*
       4300-CALC-TOTALS.
      *  ROUND EMI TO PAISA (HALF-UP, SAME AS EXCEL ROUND(X,2)).       *
      *  TOTAL PAYABLE = ROUNDED EMI * N                               *
      *  TOTAL INTEREST = TOTAL PAYABLE - PRINCIPAL                    *
      *================================================================*
           COMPUTE WS-EMI-ROUNDED ROUNDED = WS-EMI-EXACT
               ON SIZE ERROR
                   PERFORM 8000-SIZE-ERROR
           END-COMPUTE

           IF WS-RC < 16
               COMPUTE WS-TOTAL-PAYABLE =
                       WS-EMI-ROUNDED * REQ-TENURE-MONTHS
                   ON SIZE ERROR
                       PERFORM 8000-SIZE-ERROR
               END-COMPUTE
           END-IF

           IF WS-RC < 16
               COMPUTE WS-TOTAL-INTEREST =
                       WS-TOTAL-PAYABLE - REQ-PRINCIPAL
      *        ROUNDING THE EMI DOWN CAN MAKE THIS SLIGHTLY NEGATIVE
      *        (E.G. 100.00 / 3 MONTHS = 33.33 X 3 = 99.99). THE
      *        RESPONSE FIELD IS UNSIGNED, SO FLOOR IT AT ZERO.
               IF WS-TOTAL-INTEREST < ZERO
                   MOVE ZERO TO WS-TOTAL-INTEREST
               END-IF

               MOVE WS-EMI-ROUNDED    TO RESP-EMI
               MOVE WS-TOTAL-INTEREST TO RESP-TOTAL-INTEREST
               MOVE WS-TOTAL-PAYABLE  TO RESP-TOTAL-PAYABLE
           END-IF.

      *================================================================*
       8000-SIZE-ERROR.
      *================================================================*
           MOVE 16 TO WS-RC
           MOVE 'CALCULATION OVERFLOW (SIZE ERROR)' TO WS-ERROR-MSG
           INITIALIZE EMI-RESPONSE.

      *================================================================*
       9000-WRITE-RESPONSE.
      *  RESPONSE RECORD ALWAYS GOES TO STDOUT (ZEROS ON ERROR).       *
      *  MESSAGE, IF ANY, GOES TO STDERR SO IT NEVER CORRUPTS THE      *
      *  FIXED-LENGTH RESPONSE RECORD.                                 *
      *================================================================*
           DISPLAY EMI-RESPONSE

           IF WS-ERROR-MSG NOT = SPACES
               DISPLAY 'EMICALC RC=' WS-RC ' '
                       FUNCTION TRIM(WS-ERROR-MSG)
                   UPON SYSERR
           END-IF.