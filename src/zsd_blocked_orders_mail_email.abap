*&---------------------------------------------------------------------*
*& Include ZSD_BLOCKED_ORDERS_MAIL_EMAIL
*& E-mail: recipients, text and all send methods
*&---------------------------------------------------------------------*

*&---------------------------------------------------------------------*
*& Recipients, subject, body
*& get_recipients: e-mail addresses held directly in distribution list
*& p_list (SO23). Nested lists and SAP user entries are not expanded.
*&---------------------------------------------------------------------*
FORM get_recipients.
  DATA lt_members TYPE STANDARD TABLE OF sodlienti1.

  CLEAR gt_addr.
  CHECK p_list IS NOT INITIAL.

  CALL FUNCTION 'SO_DLI_READ_API1'
    EXPORTING
      dli_name    = p_list
      shared_dli  = 'X'
    TABLES
      dli_entries = lt_members
    EXCEPTIONS
      OTHERS      = 1.
  CHECK sy-subrc = 0.

  LOOP AT lt_members INTO DATA(ls_member).
    IF ls_member-member_adr CS '@'.
      APPEND CONV ad_smtpadr( ls_member-member_adr ) TO gt_addr.
    ENDIF.
  ENDLOOP.

  SORT gt_addr.
  DELETE ADJACENT DUPLICATES FROM gt_addr.
ENDFORM.

* File name, subject and HTML body. No orders: a short "none" mail.
FORM build_text.
  DATA(lv_date) = |{ sy-datum DATE = USER }|.
  gv_file = |Blocked_Orders_{ sy-datum }.xlsx|.

  IF gt_out IS INITIAL.
    gv_subject = |Blocked sales orders { lv_date }: none|.
    gv_body    = |<p>There are no blocked sales orders for this run.</p>|.
  ELSE.
    gv_subject = |Blocked sales orders { lv_date }: { lines( gt_out ) } orders|.
    gv_body    = |<p>Blocked sales orders as of { lv_date } are attached.</p>| &&
                 |<p>Credit: { gv_cnt_cr }<br>Delivery: { gv_cnt_dl }<br>| &&
                 |Billing: { gv_cnt_bl }</p>|.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*& Send option 1: CL_BCS
*&---------------------------------------------------------------------*
FORM send_cl_bcs.
  TRY.
      DATA(lo_send) = cl_bcs=>create_persistent( ).

      DATA(lo_doc) = cl_document_bcs=>create_document(
        i_type    = 'HTM'
        i_text    = cl_bcs_convert=>string_to_soli( gv_body )
        i_subject = CONV #( gv_subject ) ).

      IF gv_xlsx IS NOT INITIAL.
        lo_doc->add_attachment(
          i_attachment_type    = 'BIN'
          i_attachment_subject = CONV #( gv_file )
          i_attachment_size    = gv_size
          i_att_content_hex    = gt_solix
          i_attachment_header  = VALUE soli_tab( ( line = |&SO_FILENAME={ gv_file }| ) ) ).
      ENDIF.

      lo_send->set_document( lo_doc ).
      lo_send->set_message_subject( gv_subject ).

      LOOP AT gt_addr INTO DATA(lv_addr).
        lo_send->add_recipient(
          cl_cam_address_bcs=>create_internet_address( lv_addr ) ).
      ENDLOOP.

      IF p_imm = abap_true.
        lo_send->set_send_immediately( abap_true ).
      ENDIF.

      IF lo_send->send( ) = abap_false.
        ROLLBACK WORK.
        MESSAGE 'CL_BCS did not accept the mail' TYPE 'E'.
      ENDIF.
      COMMIT WORK.
      MESSAGE 'Mail handed over with CL_BCS, check SOST' TYPE 'S'.
    CATCH cx_bcs INTO DATA(lx_bcs).
      ROLLBACK WORK.
      MESSAGE |Mail failed: { lx_bcs->get_text( ) }| TYPE 'E'.
  ENDTRY.
ENDFORM.

*&---------------------------------------------------------------------*
*& Send options 2 and 3: CL_BCS_MAIL_MESSAGE
*& If your release does not have the class: remove these three FORMs,
*& the R_SYNC and R_ASYN radio buttons and their two WHEN branches
*&---------------------------------------------------------------------*
FORM build_mail_message CHANGING co_mail TYPE REF TO cl_bcs_mail_message
                        RAISING  cx_bcs_mail.
  co_mail = cl_bcs_mail_message=>create_instance( ).
  co_mail->set_sender( CONV #( p_send ) ).
  LOOP AT gt_addr INTO DATA(lv_addr).
    co_mail->add_recipient( CONV #( lv_addr ) ).
  ENDLOOP.
  co_mail->set_subject( CONV #( gv_subject ) ).
  co_mail->set_main( cl_bcs_mail_textpart=>create_text_html( gv_body ) ).

  IF gv_xlsx IS NOT INITIAL.
    co_mail->add_attachment( cl_bcs_mail_binarypart=>create_instance(
      iv_content      = gv_xlsx
      iv_content_type = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
      iv_filename     = CONV #( gv_file ) ) ).
  ENDIF.
ENDFORM.

* send( ) delivers straight away, so no COMMIT WORK here
FORM send_mail_sync.
  DATA lo_mail TYPE REF TO cl_bcs_mail_message.

  TRY.
      PERFORM build_mail_message CHANGING lo_mail.
      lo_mail->send( ).
      MESSAGE 'Mail sent, check Monitor Email Transmissions' TYPE 'S'.
    CATCH cx_bcs_mail INTO DATA(lx_mail).
      MESSAGE |Mail failed: { lx_mail->get_text( ) }| TYPE 'E'.
  ENDTRY.
ENDFORM.

* send_async( ) only queues the mail; COMMIT WORK releases it
FORM send_mail_async.
  DATA lo_mail TYPE REF TO cl_bcs_mail_message.

  TRY.
      PERFORM build_mail_message CHANGING lo_mail.
      lo_mail->send_async( ).
      COMMIT WORK.
      MESSAGE 'Mail queued, check Monitor Email Transmissions' TYPE 'S'.
    CATCH cx_bcs_mail INTO DATA(lx_mail).
      ROLLBACK WORK.
      MESSAGE |Mail failed: { lx_mail->get_text( ) }| TYPE 'E'.
  ENDTRY.
ENDFORM.

*&---------------------------------------------------------------------*
*& SO_OBJECT_SEND: reference only, NOT performed anywhere
*& Not released by SAP. Sends the body only, without the Excel file.
*&---------------------------------------------------------------------*
FORM send_so_object.
  DATA: ls_header    TYPE sood1,
        lt_content   TYPE soli_tab,
        lt_receivers TYPE STANDARD TABLE OF soos1.

  ls_header-objla    = sy-langu.
  ls_header-objnam   = 'BLOCKEDSO'.
  ls_header-objdes   = gv_subject.
  ls_header-file_ext = 'HTM'.

  lt_content = cl_bcs_convert=>string_to_soli( gv_body ).

  LOOP AT gt_addr INTO DATA(lv_addr).
    APPEND VALUE #( recextnam = lv_addr
                    recesc    = 'E'
                    sndart    = 'INT'
                    sndpri    = '1' ) TO lt_receivers.
  ENDLOOP.

  CALL FUNCTION 'SO_OBJECT_SEND'
    EXPORTING
      object_hd_change = ls_header
      object_type      = 'RAW'
      owner            = sy-uname
    TABLES
      objcont          = lt_content
      receivers        = lt_receivers
    EXCEPTIONS
      OTHERS           = 1.
  IF sy-subrc = 0.
    COMMIT WORK.
  ENDIF.
ENDFORM.
