# Functional spec: blocked sales order selection and extraction

Dec 27, 2026

## Purpose and scope

A daily background report on S/4HANA on-premise finds open sales orders with a credit, delivery or billing block. It returns one row per order for the Excel file.

- **In scope:** selecting, filtering, combining and extracting blocked orders.
- **Out of scope:** releasing blocks, email sending, quotations, contracts and deliveries.
- **Users:** the team on the recipient list reads the result. The job user runs the report.

## Selection criteria and block rules

An order is listed when it passes every filter and has at least one of the ticked block types.

| Filter | Rule | Field to verify |
| --- | --- | --- |
| Document type | Sales orders only | VBAK-VBTYP = C |
| Open orders | Overall status is not completed | VBAK-GBSTK not C |
| Sales organisation | As entered on the selection screen | VBAK-VKORG |
| Order number | As entered, blank means all | VBAK-VBELN |
| Order date | As entered, blank means all | VBAK-ERDAT |
| Authorisation | Job user may display the sales area | Object V\_VBAK\_VKO |

| Block | Order counts as blocked when | Field to verify |
| --- | --- | --- |
| Credit | Overall credit status is B or C (check not passed). Blank, A and D are not blocked | VBAK-CMGST |
| Delivery | The header block is filled, or any schedule line block on a non-rejected item | VBAK-LIFSK, VBEP-LIFSP |
| Billing | The header block is filled, or any block on a non-rejected item | VBAK-FAKSK, VBAP-FAKSP |

An item is rejected when it has a rejection reason (VBAP-ABGRU). The credit values assume your system records the check result in VBAK-CMGST.

## Extraction steps and output columns

The report reads candidate orders once, evaluates each block type, then returns one row per order.

1. Validate the selection screen: at least one block type, a valid layout.
2. Keep only the sales organisations the job user is authorised to display. If one is refused, stop the run.
3. Read open sales order headers that match the filters.
4. Read items and schedule lines for those orders only, in one read each, not order by order.
5. Drop rejected items.
6. Set a credit, delivery and billing flag for each order.
7. Keep orders with at least one flag among the ticked block types.
8. Add the customer name and block descriptions.
9. Sort by order date, oldest first, then order number.
10. Apply the chosen layout and pass the rows to the Excel step.

| Column | Source | Note |
| --- | --- | --- |
| Sales order | VBAK-VBELN |  |
| Order date | VBAK-ERDAT |  |
| Sales organisation | VBAK-VKORG |  |
| Customer and name | VBAK-KUNNR, KNA1-NAME1 | Sold-to party |
| Net value and currency | VBAK-NETWR, VBAK-WAERK |  |
| Credit status | VBAK-CMGST | Shown as text |
| Delivery block | Header or first blocked schedule line | Code and description |
| Billing block | Header or first blocked item | Code and description |
| Created by | VBAK-ERNAM |  |

When several items carry different block codes, the draft shows the header code first, else the lowest item number.

## Requirements and acceptance criteria

| ID | Requirement | Accepted when |
| --- | --- | --- |
| FR-1 | Select open sales orders using the screen filters | A completed order and a quotation do not appear |
| FR-2 | Detect credit blocks | An order with status B or C appears; one released by credit (D) does not |
| FR-3 | Detect delivery blocks at header and schedule line | An order blocked only on a schedule line appears |
| FR-4 | Detect billing blocks at header and item | An order blocked only on one item appears |
| FR-5 | Ignore rejected items | A block only on a rejected item does not list the order |
| FR-6 | Return one row per order | An order with two block types appears once with both shown |
| FR-7 | Respect the block type checkboxes | With only Credit ticked, an order with only a billing block does not appear |
| FR-8 | Enforce authorisation | A refused sales organisation stops the run and no partial list is produced |
| FR-9 | Handle an empty result | The report returns zero rows without error and logs the count |

Performance target (assumed, to confirm): the run finishes within 10 minutes at the expected daily volume.

## Open questions and assumptions

The rules above are a draft: field names and status values have not been checked in your system.

- [ ] SAP describes a case where an order shows [Completed while credit is Not Approved](https://userapps.support.sap.com/sap/support/knowledge/en/3209251). The open-order filter would drop it. Should it be listed?
- [ ] Which credit management setup is in use, and does VBAK-CMGST reflect it?
- [ ] Are returns, credit memo requests or debit memo requests needed? The draft excludes them.
- [ ] Should the order date filter use creation date (assumed) or document date?
- [ ] Which columns, sales organisations and daily volume apply?
- [ ] Are header-level blocks enough, or must item and schedule line blocks count (assumed yes)?
