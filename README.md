# Blocked sales orders email (ABAP)

A report for S/4HANA on-premise that runs as a background job and emails a daily list of blocked sales orders (credit, delivery, billing) as an Excel file.

**Status:** draft. The code has not been syntax-checked or run on an SAP system.

## Contents

| Path | What it is |
|---|---|
| `src/` | The report: main program and four includes |
| `snippets/` | Code samples: send options, and layout-based Excel (manual `.xls`, SALV `.xlsx`) |
| `snippets/ztest_so_mail.txt` | Small standalone example: top 10 sales orders mailed as `.xlsx` with SALV and `CL_BCS` |
| `docs/functional-spec.md` | How blocked orders are selected and extracted |
| `docs/technical-dry-run.pptx`, `.md` | Design walkthrough, as slides and as text |
| `docs/email-options.md` | Guide to sending email from ABAP |

The spec was written before the code. The report now uses SALV for the layout, the display and the `.xlsx` file, and has a display-only option and a sender address field.

## Setup

1. In `SE38`, create report `ZSD_BLOCKED_ORDERS_MAIL` and includes `_TOP`, `_DATA`, `_ALV`, `_EMAIL` (type I) in a development system, paste each file and activate them together.
2. Add the selection texts listed in the program header.
3. Run with `P_SHOW` ticked, check a few orders in `VA03`, and save a global layout (name starting with `/`).
4. Create a shared distribution list in `SO23` containing only yourself, send with `CL_BCS`, and check `SOST`.
5. Schedule in `SM36` with a saved variant.

## Check before use

- `CL_BCS_MAIL_MESSAGE` may not exist in your release. The code comments say what to remove.
- Run in background with a saved layout, and check that hidden columns, column order, sorting and filters carry into the Excel file.
- The distribution list must have e-mail addresses as direct members.
