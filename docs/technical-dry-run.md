# Technical dry run: blocked sales orders email

A reasoned walkthrough of the draft design, not an execution. It was written before the code.


## Daily blocked sales orders emailed as Excel

S/4HANA on-premise · Custom report run as a background job

This is a reasoned walkthrough of a draft design. Nothing has been executed or measured.

## Why a custom report, not the standard job spool mail?

| Need                                   | Standard spool list recipient (job step, SM36 / SM37) | Custom report                    |
|----------------------------------------|-------------------------------------------------------|----------------------------------|
| Real .xlsx attachment                  | Not available. This is the deciding reason            | Yes, built by the report         |
| Own subject and body with block counts | Limited                                               | Yes                              |
| Short “none” mail on an empty day      | Depends on the report producing spool output          | Yes, controlled by the report    |
| Effort and upkeep                      | Configuration only                                    | Code to build, test and maintain |

Decision: the standard background job still does the scheduling. Only the file and the email are custom.

Rejected option: standard spool mail, because the business needs Excel (.xlsx).

## Scope and assumptions

The job’s standard spool recipient option can’t send a real .xlsx file, so a custom report builds and sends it.

### Confirmed by you

- S/4HANA on-premise
- Daily background job, email after every run
- Credit, delivery and billing blocks
- Excel attachment by chosen layout
- Selectable send methods
- One fixed recipient list

### Assumed, please correct

- Classic ABAP, CL_BCS by default, release unknown
- List kept as an SAP distribution list (SO23)
- Internal recipients only
- Open orders only, up to a few thousand rows
- No blocked orders: still send a short mail

Out of scope: releasing blocks, per-salesperson mails, approvals, Fiori screens.

## Draft architecture

| Component      | What it does                                         | Connects to                   |
|----------------|------------------------------------------------------|-------------------------------|
| Background job | Starts the report daily with a saved variant         | Report                        |
| Report         | Checks input, runs the steps, writes the job log     | All parts                     |
| Order data     | Reads blocked sales orders                           | Sales tables or CDS views     |
| Excel builder  | Turns rows into an .xlsx file (CL_SALV_TABLE to XML) | Report                        |
| Mail           | Sends by the method chosen on screen                 | Distribution list, SAPconnect |
| SMTP and SOST  | Delivers and records send status                     | Mail server                   |

## What the job variant controls

| Block       | Field                                        | Purpose                            |
|-------------|----------------------------------------------|------------------------------------|
| Selection   | Sales org, order number, order date          | Which orders are read              |
| Block types | Checkboxes: credit, delivery, billing        | Which blocks are included          |
| Output      | Layout (ALV layout variant, with value help) | Which Excel columns, in what order |
| Recipients  | Distribution list                            | Who gets the mail                  |
| Send method | Radio buttons, one of three                  | Which routine sends                |
| Send timing | Checkbox: send immediately (CL_BCS only)     | Skip the wait for the send job     |

Layout flow: chosen layout → column list → output table → .xlsx → attachment. Blank layout uses the default columns.

To prove early: the XLSX export must respect the layout in a background run. If not, the report builds the columns from the layout itself.

## Stop with an error before anything is sent

| Check                                                       | When it fails                        | Error message (draft)                   |
|-------------------------------------------------------------|--------------------------------------|-----------------------------------------|
| Layout exists for this report (REUSE_ALV_VARIANT_EXISTENCE) | Mistyped or deleted layout           | Layout &1 does not exist                |
| Layout is global (name starts with /)                       | User layout the job user may not see | Use a global layout for background runs |
| Layout has at least one visible column                      | Excel would be empty                 | Layout &1 has no visible columns        |
| At least one block type ticked                              | Nothing to select                    | Select a block type                     |
| Distribution list exists and has addresses                  | Nobody would get the mail            | List &1 has no recipients               |

Layout checks run at selection screen on the layout field, with value help to pick a valid one. A blank layout is allowed and uses the default columns.

The checks run again when the job starts. If a layout was deleted since scheduling, the job cancels and no mail goes out.

## The job starts the report

| Item         | Detail                                                            |
|--------------|-------------------------------------------------------------------|
| Trigger      | Daily schedule, for example 07:00                                 |
| Acts         | Background scheduler, under a dedicated job user                  |
| Sample input | Variant: sales org 1000, all three block types, list ZBLOCKED_SO  |
| Processing   | Report checks the variant and the user’s sales-area authorization |
| Data read    | Variant, authorization values                                     |
| Output       | Valid run parameters, start message in the job log                |

## Read the blocked sales orders

| Block    | Where it is held (to verify)                | Rule in this draft                                     |
|----------|---------------------------------------------|--------------------------------------------------------|
| Credit   | VBAK-CMGST, credit status                   | Status B or C. Depends on your credit management setup |
| Delivery | VBAK-LIFSK header, VBEP-LIFSP schedule line | Any block filled                                       |
| Billing  | VBAK-FAKSK header, VBAP-FAKSP item          | Any block filled                                       |

Completed orders are left out. One row per order, with all its block types side by side, so an order with two blocks appears once.

## What the Excel rows would look like

| Order      | Customer   | Order date | Net value    | Credit  | Delivery | Billing |
|------------|------------|------------|--------------|---------|----------|---------|
| 0000012001 | Customer A | 21.12.2026 | 4,50,000 INR | Blocked | –        | –       |
| 0000012007 | Customer B | 23.12.2026 | 82,500 INR   | –       | 01       | –       |
| 0000012015 | Customer C | 24.12.2026 | 1,20,000 INR | –       | 01       | 02      |

All values are made up. The numbers under Delivery and Billing are block codes; the real file would also show their descriptions.

Open question: which columns does the team need, for example sales area, creator, block reason or days blocked?

## Build the .xlsx file in memory

| Item         | Detail                                                                |
|--------------|-----------------------------------------------------------------------|
| Trigger      | At least one blocked order was found                                  |
| Sample input | The 3 sample rows                                                     |
| Processing   | CL_SALV_TABLE turns the table into XLSX, with nothing shown on screen |
| Stored       | Nothing on disk, the file stays in memory                             |
| Output       | Binary file, Blocked_Orders_20261228.xlsx                             |

**LT_VARIANT_LOAD / REUSE_ALV_VARIANT_SELECT** are used to get the exact fields in the layout.

Alternative: abap2xlsx (open source) gives more formatting control but must be installed.

## Compose the email and hand it over

| Item         | Detail                                                                     |
|--------------|----------------------------------------------------------------------------|
| Sample input | Excel file and distribution list ZBLOCKED_SO                               |
| Subject      | Blocked sales orders 28.12.2026: 3 orders                                  |
| Body         | Run date, count per block type, note about the attachment                  |
| Processing   | Binary attachment with the .xlsx file name, send request, then COMMIT WORK |
| Stored       | Send request saved in SAP, visible in SOST                                 |

This walkthrough shows the default, CL_BCS. The other methods are on the next slide.

## One PERFORM routine per method

| Method                       | Routine         | Commit     | Recipients                 | Note                                   |
|------------------------------|-----------------|------------|----------------------------|----------------------------------------|
| SO_OBJECT_SEND (not offered) | send_so_object  | Required   | List expanded to addresses | Written for reference, never performed |
| CL_BCS (default)             | send_cl_bcs     | Required   | List used directly         | Recommended                            |
| Mail message, send           | send_mail_sync  | Not needed | List expanded to addresses | Job waits, status returned             |
| Mail message, send_async     | send_mail_async | Required   | List expanded to addresses | Check Monitor Email Transmissions      |

Common steps run once: read orders → apply layout → build_excel → PERFORM the routine picked by radio button (three choices). Only one method runs, so no duplicate mails.

The last two need a release that has CL_BCS_MAIL_MESSAGE. Without it the report won’t pass the syntax check, so those routines would be left out.

FORM routines are obsolete style but valid in classic ABAP. Used here because you asked for them.

## Deliver and monitor

| Item        | Detail                                                  |
|-------------|---------------------------------------------------------|
| Trigger     | Send job RSCONN01, or immediate send if set             |
| Processing  | SAPconnect passes the mail to the mail server over SMTP |
| Data stored | Send status in SOST, run messages in the job log (SM37) |
| Output      | Recipients get one mail with the Excel file             |

A finished job only means the mail was handed over. Delivery is confirmed in SOST.

## A day with no blocked orders

### What happens

The selection returns no rows. The report skips the Excel step and writes “0 orders” to the job log.

### What recipients get

Subject: Blocked sales orders 28.12.2026: none.

A short body and no attachment.

This keeps your rule of an email after every run, and silence then signals a problem.

## Failure scenarios

| Scenario                         | What happens                                                         | Recovery                           |
|----------------------------------|----------------------------------------------------------------------|------------------------------------|
| Bad input: list missing or empty | No recipients, error in job log, job ends as cancelled               | Fix list, rerun                    |
| Mail server down                 | Job can finish, mail stays unsent or in error in SOST                | Basis fixes SMTP, resend from SOST |
| Long run or timeout              | No dialog time limit in background, but a slow query delays the mail | Tune the selection                 |
| Duplicate request: job run twice | Two mails are sent                                                   | Accepted in this draft             |
| No permission for sales area     | Run stops, so no partial list goes out                               | Correct the job user’s roles       |
| High load: very large list       | Attachment may exceed the mail server’s limit                        | Set a row or size limit            |
| Layout missing or deleted        | Error at selection screen, job cancels                               | Correct the variant                |
| Program dump                     | Report can’t send its own failure mail                               | Monitor the job in SM37            |

## Dry run results

| Scenario               | Expected behaviour                 | Result                      |
|------------------------|------------------------------------|-----------------------------|
| Orders found           | One mail with Excel file           | Pass on paper               |
| No orders              | Short mail, no attachment          | Pass on paper               |
| Invalid list           | Job cancels with a clear message   | Pass on paper               |
| Mail server down       | Visible in SOST and fixed by Basis | Gap: who watches SOST?      |
| Job run twice          | Duplicate mail                     | Gap: accept or block?       |
| Program dump           | Someone is alerted                 | Gap: job alerting           |
| Credit block selection | Correct orders listed              | Unknown: credit setup       |
| Large list             | Mail is accepted                   | Unknown: volume, size limit |

“Pass on paper” comes from reasoning through the design. Nothing has been run.

## Gaps, risks and open questions

### Risks

- Credit block fields differ with the credit management setup
- Customer data leaves SAP by email
- A distribution list can gain external addresses
- Layout may not carry into XLSX in background

### Open questions

- Which S/4HANA release?
- How many blocked orders a day?
- Which columns, and which sales orgs?
- Who is alerted if the job or mail fails?
- Deadline and team rules?

