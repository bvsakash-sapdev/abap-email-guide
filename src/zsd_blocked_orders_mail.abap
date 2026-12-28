*&---------------------------------------------------------------------*
*& Report ZSD_BLOCKED_ORDERS_MAIL
*&---------------------------------------------------------------------*
*& Daily list of blocked sales orders, mailed as .xlsx
*& S/4HANA on-premise, scheduled as a background job
*&
*& Selection texts (Goto > Text elements > Selection texts):
*&   S_VKORG Sales organisation     S_VBELN Sales order
*&   S_ERDAT Created on             P_CRED  Credit block
*&   P_DELI  Delivery block         P_BILL  Billing block
*&   P_VARI  Layout                 P_SHOW  Display only, no mail
*&   P_LIST  Distribution list      P_SEND  Sender address
*&   R_BCS   Send with CL_BCS       R_SYNC  Mail message, send
*&   R_ASYN  Mail message, async    P_IMM   Send immediately (CL_BCS)
*&---------------------------------------------------------------------*
REPORT zsd_blocked_orders_mail.

* Flow of a run:
*   read_orders -> build_output -> get_recipients -> build_excel
*   -> build_text -> one send routine (radio button)
* With "Display only" ticked, the ALV is shown and no mail is sent.
* Includes: _TOP declarations, _DATA selection, _ALV layout and Excel,
* _EMAIL recipients and sending.
INCLUDE zsd_blocked_orders_mail_top.   "Global declarations, selection screen

*----------------------------------------------------------------------*
* Selection screen events
*----------------------------------------------------------------------*
AT SELECTION-SCREEN ON VALUE-REQUEST FOR p_vari.
  PERFORM f4_layout.

AT SELECTION-SCREEN ON p_vari.
  PERFORM check_layout.

* These checks also run when the job starts with its variant
AT SELECTION-SCREEN.
  IF p_cred IS INITIAL AND p_deli IS INITIAL AND p_bill IS INITIAL.
    MESSAGE 'Select at least one block type' TYPE 'E'.
  ENDIF.

  IF p_show IS INITIAL.
    PERFORM get_recipients.
    IF gt_addr IS INITIAL.
      MESSAGE |List { p_list } does not exist or has no e-mail addresses| TYPE 'E'.
    ENDIF.
    IF r_bcs IS INITIAL AND p_send IS INITIAL.
      MESSAGE 'Enter a sender address for the mail message options' TYPE 'E'.
    ENDIF.
  ENDIF.

*----------------------------------------------------------------------*
* Main flow
*----------------------------------------------------------------------*
START-OF-SELECTION.
  PERFORM read_orders.
  PERFORM build_output.

  IF p_show = abap_true.
    PERFORM display_alv.
    RETURN.
  ENDIF.

  PERFORM get_recipients.
  IF gt_out IS NOT INITIAL.
    PERFORM build_excel.
  ENDIF.
  PERFORM build_text.

  CASE abap_true.
    WHEN r_bcs.
      PERFORM send_cl_bcs.
    WHEN r_sync.
      PERFORM send_mail_sync.
    WHEN r_asyn.
      PERFORM send_mail_async.
  ENDCASE.
* send_so_object is kept for reference and is intentionally not performed.

INCLUDE zsd_blocked_orders_mail_data.   "Data extraction and filtering
INCLUDE zsd_blocked_orders_mail_alv.   "Layout, ALV, Excel
INCLUDE zsd_blocked_orders_mail_email.   "E-mail
