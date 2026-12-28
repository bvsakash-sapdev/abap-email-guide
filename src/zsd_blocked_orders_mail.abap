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

TYPES: BEGIN OF ty_vbak,
         vbeln TYPE vbak-vbeln,
         erdat TYPE vbak-erdat,
         ernam TYPE vbak-ernam,
         vkorg TYPE vbak-vkorg,
         vtweg TYPE vbak-vtweg,
         spart TYPE vbak-spart,
         kunnr TYPE vbak-kunnr,
         netwr TYPE vbak-netwr,
         waerk TYPE vbak-waerk,
         cmgst TYPE vbak-cmgst,
         lifsk TYPE vbak-lifsk,
         faksk TYPE vbak-faksk,
       END OF ty_vbak,
       BEGIN OF ty_vbap,
         vbeln TYPE vbap-vbeln,
         posnr TYPE vbap-posnr,
         abgru TYPE vbap-abgru,
         faksp TYPE vbap-faksp,
       END OF ty_vbap,
       BEGIN OF ty_vbep,
         vbeln TYPE vbep-vbeln,
         posnr TYPE vbep-posnr,
         etenr TYPE vbep-etenr,
         lifsp TYPE vbep-lifsp,
       END OF ty_vbep,
       BEGIN OF ty_out,
         vbeln     TYPE vbak-vbeln,
         erdat     TYPE vbak-erdat,
         vkorg     TYPE vbak-vkorg,
         kunnr     TYPE vbak-kunnr,
         name1     TYPE kna1-name1,
         netwr     TYPE vbak-netwr,
         waerk     TYPE vbak-waerk,
         cmgst_txt TYPE c LENGTH 30,
         lifsk     TYPE vbak-lifsk,
         lifsk_txt TYPE tvlst-vtext,
         faksk     TYPE vbak-faksk,
         faksk_txt TYPE tvfst-vtext,
         ernam     TYPE vbak-ernam,
       END OF ty_out.

DATA: gs_scr     TYPE vbak,
      gt_vbak    TYPE STANDARD TABLE OF ty_vbak,
      gt_vbap    TYPE SORTED TABLE OF ty_vbap WITH UNIQUE KEY vbeln posnr,
      gt_vbep    TYPE SORTED TABLE OF ty_vbep WITH NON-UNIQUE KEY vbeln posnr,
      gt_out     TYPE STANDARD TABLE OF ty_out,
      gt_fcat    TYPE slis_t_fieldcat_alv,
      gt_sort    TYPE slis_t_sortinfo_alv,
      gt_addr    TYPE STANDARD TABLE OF ad_smtpadr,
      gv_cnt_cr  TYPE i,
      gv_cnt_dl  TYPE i,
      gv_cnt_bl  TYPE i,
      gv_xlsx    TYPE xstring,
      gv_file    TYPE string,
      gv_subject TYPE string,
      gv_body    TYPE string.

*----------------------------------------------------------------------*
* Selection screen
*----------------------------------------------------------------------*
SELECT-OPTIONS: s_vkorg FOR gs_scr-vkorg,
                s_vbeln FOR gs_scr-vbeln,
                s_erdat FOR gs_scr-erdat.

PARAMETERS: p_cred AS CHECKBOX DEFAULT 'X',
            p_deli AS CHECKBOX DEFAULT 'X',
            p_bill AS CHECKBOX DEFAULT 'X'.

PARAMETERS: p_vari TYPE disvariant-variant,
            p_show AS CHECKBOX.

PARAMETERS: p_list TYPE so_obj_nam,
            p_send TYPE ad_smtpadr.

PARAMETERS: r_bcs  RADIOBUTTON GROUP snd DEFAULT 'X',
            r_sync RADIOBUTTON GROUP snd,
            r_asyn RADIOBUTTON GROUP snd,
            p_imm  AS CHECKBOX.

*----------------------------------------------------------------------*
* Selection screen events
*----------------------------------------------------------------------*
AT SELECTION-SCREEN ON VALUE-REQUEST FOR p_vari.
  PERFORM f4_layout.

AT SELECTION-SCREEN ON p_vari.
  PERFORM check_layout.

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
  PERFORM load_layout.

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

*&---------------------------------------------------------------------*
*& Layout: value help, check, field catalog
*&---------------------------------------------------------------------*
FORM f4_layout.
  DATA: ls_variant TYPE disvariant,
        lv_exit    TYPE c LENGTH 1.

  ls_variant-report = sy-repid.
  CALL FUNCTION 'REUSE_ALV_VARIANT_F4'
    EXPORTING
      is_variant = ls_variant
      i_save     = 'A'
    IMPORTING
      e_exit     = lv_exit
      es_variant = ls_variant
    EXCEPTIONS
      OTHERS     = 1.
  IF sy-subrc = 0 AND lv_exit IS INITIAL.
    p_vari = ls_variant-variant.
  ENDIF.
ENDFORM.

FORM check_layout.
  DATA ls_variant TYPE disvariant.

  CHECK p_vari IS NOT INITIAL.

  IF p_vari(1) <> '/'.
    MESSAGE 'Use a global layout (name starts with /)' TYPE 'E'.
  ENDIF.

  ls_variant-report  = sy-repid.
  ls_variant-variant = p_vari.
  CALL FUNCTION 'REUSE_ALV_VARIANT_EXISTENCE'
    EXPORTING
      i_save     = 'A'
    CHANGING
      cs_variant = ls_variant
    EXCEPTIONS
      OTHERS     = 1.
  IF sy-subrc <> 0.
    MESSAGE |Layout { p_vari } does not exist| TYPE 'E'.
  ENDIF.

  PERFORM load_layout.
  LOOP AT gt_fcat TRANSPORTING NO FIELDS WHERE no_out IS INITIAL.
    RETURN.
  ENDLOOP.
  MESSAGE |Layout { p_vari } has no visible columns| TYPE 'E'.
ENDFORM.

FORM add_field USING pv_name TYPE clike pv_reftab TYPE clike
                     pv_reffld TYPE clike pv_text TYPE clike.
  DATA ls_fcat TYPE slis_fieldcat_alv.

  ls_fcat-fieldname     = pv_name.
  ls_fcat-tabname       = 'GT_OUT'.
  ls_fcat-ref_tabname   = pv_reftab.
  ls_fcat-ref_fieldname = pv_reffld.
  ls_fcat-seltext_l     = pv_text.
  ls_fcat-seltext_m     = pv_text.
  ls_fcat-seltext_s     = pv_text.
  ls_fcat-col_pos       = lines( gt_fcat ) + 1.
  IF pv_name = 'NETWR'.
    ls_fcat-cfieldname = 'WAERK'.
  ENDIF.
  IF pv_name = 'CMGST_TXT'.
    ls_fcat-outputlen = 30.
  ENDIF.
  APPEND ls_fcat TO gt_fcat.
ENDFORM.

FORM load_layout.
  DATA: ls_variant TYPE disvariant,
        lt_default TYPE slis_t_fieldcat_alv.

  CLEAR: gt_fcat, gt_sort.
  PERFORM add_field USING 'VBELN'     'VBAK'  'VBELN' 'Sales order'.
  PERFORM add_field USING 'ERDAT'     'VBAK'  'ERDAT' 'Created on'.
  PERFORM add_field USING 'VKORG'     'VBAK'  'VKORG' 'Sales org'.
  PERFORM add_field USING 'KUNNR'     'VBAK'  'KUNNR' 'Customer'.
  PERFORM add_field USING 'NAME1'     'KNA1'  'NAME1' 'Name'.
  PERFORM add_field USING 'NETWR'     'VBAK'  'NETWR' 'Net value'.
  PERFORM add_field USING 'WAERK'     'VBAK'  'WAERK' 'Currency'.
  PERFORM add_field USING 'CMGST_TXT' ''      ''      'Credit status'.
  PERFORM add_field USING 'LIFSK'     'VBAK'  'LIFSK' 'Deliv. block'.
  PERFORM add_field USING 'LIFSK_TXT' 'TVLST' 'VTEXT' 'Delivery block text'.
  PERFORM add_field USING 'FAKSK'     'VBAK'  'FAKSK' 'Bill. block'.
  PERFORM add_field USING 'FAKSK_TXT' 'TVFST' 'VTEXT' 'Billing block text'.
  PERFORM add_field USING 'ERNAM'     'VBAK'  'ERNAM' 'Created by'.

  CHECK p_vari IS NOT INITIAL.

  lt_default         = gt_fcat.
  ls_variant-report  = sy-repid.
  ls_variant-variant = p_vari.
  CALL FUNCTION 'REUSE_ALV_VARIANT_SELECT'
    EXPORTING
      i_dialog            = space
      i_tabname_header    = 'GT_OUT'
      it_default_fieldcat = lt_default
    IMPORTING
      et_fieldcat         = gt_fcat
      et_sort             = gt_sort
    CHANGING
      cs_variant          = ls_variant
    EXCEPTIONS
      OTHERS              = 1.
  IF sy-subrc <> 0.
    MESSAGE |Layout { p_vari } could not be loaded| TYPE 'E'.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*& Selection and extraction
*&---------------------------------------------------------------------*
FORM read_orders.
  SELECT vbeln, erdat, ernam, vkorg, vtweg, spart, kunnr,
         netwr, waerk, cmgst, lifsk, faksk
    FROM vbak
    WHERE vbtyp = 'C'
      AND gbstk <> 'C'
      AND vkorg IN @s_vkorg
      AND vbeln IN @s_vbeln
      AND erdat IN @s_erdat
    INTO TABLE @gt_vbak.

  CHECK gt_vbak IS NOT INITIAL.
  PERFORM check_authority.

  SELECT vbeln, posnr, abgru, faksp
    FROM vbap
    FOR ALL ENTRIES IN @gt_vbak
    WHERE vbeln = @gt_vbak-vbeln
    INTO TABLE @gt_vbap.

  SELECT vbeln, posnr, etenr, lifsp
    FROM vbep
    FOR ALL ENTRIES IN @gt_vbak
    WHERE vbeln = @gt_vbak-vbeln
      AND lifsp <> @space
    INTO TABLE @gt_vbep.
ENDFORM.

* One refused sales area stops the run, so no partial list goes out
FORM check_authority.
  DATA lt_area TYPE STANDARD TABLE OF ty_vbak.

  lt_area = gt_vbak.
  SORT lt_area BY vkorg vtweg spart.
  DELETE ADJACENT DUPLICATES FROM lt_area COMPARING vkorg vtweg spart.

  LOOP AT lt_area INTO DATA(ls_area).
    AUTHORITY-CHECK OBJECT 'V_VBAK_VKO'
      ID 'VKORG' FIELD ls_area-vkorg
      ID 'VTWEG' FIELD ls_area-vtweg
      ID 'SPART' FIELD ls_area-spart
      ID 'ACTVT' FIELD '03'.
    IF sy-subrc <> 0.
      MESSAGE |No authorisation for sales area { ls_area-vkorg }/{ ls_area-vtweg }/{ ls_area-spart }| TYPE 'E'.
    ENDIF.
  ENDLOOP.
ENDFORM.

FORM build_output.
  DATA: ls_out    TYPE ty_out,
        lv_credit TYPE abap_bool,
        lv_lifsk  TYPE vbak-lifsk,
        lv_faksk  TYPE vbak-faksk.

  LOOP AT gt_vbak INTO DATA(ls_vbak).
    lv_credit = xsdbool( ls_vbak-cmgst = 'B' OR ls_vbak-cmgst = 'C' ).
    lv_lifsk  = ls_vbak-lifsk.
    lv_faksk  = ls_vbak-faksk.

*   Delivery block: header first, else first schedule line of a live item
    IF lv_lifsk IS INITIAL.
      LOOP AT gt_vbep INTO DATA(ls_vbep) WHERE vbeln = ls_vbak-vbeln.
        READ TABLE gt_vbap INTO DATA(ls_item)
             WITH TABLE KEY vbeln = ls_vbep-vbeln posnr = ls_vbep-posnr.
        IF sy-subrc = 0 AND ls_item-abgru IS INITIAL.
          lv_lifsk = ls_vbep-lifsp.
          EXIT.
        ENDIF.
      ENDLOOP.
    ENDIF.

*   Billing block: header first, else lowest live item
    IF lv_faksk IS INITIAL.
      LOOP AT gt_vbap INTO ls_item WHERE vbeln = ls_vbak-vbeln
                                     AND abgru IS INITIAL
                                     AND faksp IS NOT INITIAL.
        lv_faksk = ls_item-faksp.
        EXIT.
      ENDLOOP.
    ENDIF.

    IF NOT ( ( p_cred = abap_true AND lv_credit = abap_true ) OR
             ( p_deli = abap_true AND lv_lifsk IS NOT INITIAL ) OR
             ( p_bill = abap_true AND lv_faksk IS NOT INITIAL ) ).
      CONTINUE.
    ENDIF.

    CLEAR ls_out.
    MOVE-CORRESPONDING ls_vbak TO ls_out.
    ls_out-lifsk = lv_lifsk.
    ls_out-faksk = lv_faksk.
    ls_out-cmgst_txt = SWITCH #( ls_vbak-cmgst
                                 WHEN 'A' THEN 'Approved'
                                 WHEN 'B' THEN 'Not approved'
                                 WHEN 'C' THEN 'Partially released'
                                 WHEN 'D' THEN 'Released'
                                 ELSE '' ).
    APPEND ls_out TO gt_out.

    IF lv_credit = abap_true.
      gv_cnt_cr = gv_cnt_cr + 1.
    ENDIF.
    IF lv_lifsk IS NOT INITIAL.
      gv_cnt_dl = gv_cnt_dl + 1.
    ENDIF.
    IF lv_faksk IS NOT INITIAL.
      gv_cnt_bl = gv_cnt_bl + 1.
    ENDIF.
  ENDLOOP.

  PERFORM add_texts.
  SORT gt_out BY erdat vbeln.
  MESSAGE |Blocked orders found: { lines( gt_out ) }| TYPE 'S'.
ENDFORM.

FORM add_texts.
  CHECK gt_out IS NOT INITIAL.

  SELECT kunnr, name1 FROM kna1
    FOR ALL ENTRIES IN @gt_out
    WHERE kunnr = @gt_out-kunnr
    INTO TABLE @DATA(lt_kna1).
  SELECT lifsp, vtext FROM tvlst
    WHERE spras = @sy-langu
    INTO TABLE @DATA(lt_tvlst).
  SELECT faksp, vtext FROM tvfst
    WHERE spras = @sy-langu
    INTO TABLE @DATA(lt_tvfst).

  LOOP AT gt_out ASSIGNING FIELD-SYMBOL(<ls_out>).
    <ls_out>-name1     = VALUE #( lt_kna1[ kunnr = <ls_out>-kunnr ]-name1 OPTIONAL ).
    <ls_out>-lifsk_txt = VALUE #( lt_tvlst[ lifsp = <ls_out>-lifsk ]-vtext OPTIONAL ).
    <ls_out>-faksk_txt = VALUE #( lt_tvfst[ faksp = <ls_out>-faksk ]-vtext OPTIONAL ).
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*& Display only: use this to create and save layouts
*&---------------------------------------------------------------------*
FORM display_alv.
  DATA ls_variant TYPE disvariant.

  ls_variant-report  = sy-repid.
  ls_variant-variant = p_vari.
  CALL FUNCTION 'REUSE_ALV_GRID_DISPLAY'
    EXPORTING
      i_callback_program = sy-repid
      it_fieldcat        = gt_fcat
      is_variant         = ls_variant
      i_save             = 'A'
    TABLES
      t_outtab           = gt_out
    EXCEPTIONS
      OTHERS             = 1.
  IF sy-subrc <> 0.
    MESSAGE 'ALV display failed' TYPE 'E'.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*& Excel: only the layout's visible columns, in its order
*&---------------------------------------------------------------------*
FORM build_excel.
  DATA: ls_template TYPE ty_out,
        lt_comp     TYPE cl_abap_structdescr=>component_table,
        lr_table    TYPE REF TO data,
        lr_line     TYPE REF TO data,
        lt_cols     TYPE slis_t_fieldcat_alv.

  FIELD-SYMBOLS: <lt_table> TYPE STANDARD TABLE,
                 <ls_line>  TYPE any.

  lt_cols = gt_fcat.
  DELETE lt_cols WHERE no_out IS NOT INITIAL.
  SORT lt_cols BY col_pos.

* Apply the layout's sort order to the rows
  DATA lt_order TYPE abap_sortorder_tab.
  DATA(lt_sort) = gt_sort.
  SORT lt_sort BY spos.
  LOOP AT lt_sort INTO DATA(ls_sort).
    APPEND VALUE #( name       = ls_sort-fieldname
                    descending = ls_sort-down ) TO lt_order.
  ENDLOOP.
  IF lt_order IS NOT INITIAL.
    SORT gt_out BY (lt_order).
  ENDIF.

  TRY.
      DATA(lo_struct) = CAST cl_abap_structdescr(
                          cl_abap_typedescr=>describe_by_data( ls_template ) ).
      DATA(lt_all) = lo_struct->get_components( ).
      LOOP AT lt_cols INTO DATA(ls_col).
        APPEND lt_all[ name = ls_col-fieldname ] TO lt_comp.
      ENDLOOP.

      DATA(lo_line)  = cl_abap_structdescr=>create( lt_comp ).
      DATA(lo_table) = cl_abap_tabledescr=>create( lo_line ).
      CREATE DATA lr_table TYPE HANDLE lo_table.
      CREATE DATA lr_line TYPE HANDLE lo_line.
      ASSIGN lr_table->* TO <lt_table>.
      ASSIGN lr_line->* TO <ls_line>.

      LOOP AT gt_out INTO DATA(ls_out).
        MOVE-CORRESPONDING ls_out TO <ls_line>.
        APPEND <ls_line> TO <lt_table>.
      ENDLOOP.

      cl_salv_table=>factory( IMPORTING r_salv_table = DATA(lo_salv)
                              CHANGING  t_table      = <lt_table> ).

      DATA(lo_columns) = lo_salv->get_columns( ).
      LOOP AT lt_cols INTO ls_col.
        DATA(lo_column) = lo_columns->get_column( CONV #( ls_col-fieldname ) ).
        lo_column->set_long_text( CONV #( ls_col-seltext_l ) ).
        lo_column->set_medium_text( CONV #( ls_col-seltext_l ) ).
        lo_column->set_short_text( CONV #( ls_col-seltext_l ) ).
      ENDLOOP.

      IF line_exists( lt_cols[ fieldname = 'NETWR' ] ) AND
         line_exists( lt_cols[ fieldname = 'WAERK' ] ).
        CAST cl_salv_column_table( lo_columns->get_column( 'NETWR' )
                                 )->set_currency_column( 'WAERK' ).
      ENDIF.

      gv_xlsx = lo_salv->to_xml( xml_type = if_salv_bs_xml=>c_type_xlsx ).
    CATCH cx_root INTO DATA(lx_error).
      MESSAGE |Excel creation failed: { lx_error->get_text( ) }| TYPE 'E'.
  ENDTRY.
ENDFORM.

*&---------------------------------------------------------------------*
*& Recipients, subject, body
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
          i_attachment_size    = CONV #( xstrlen( gv_xlsx ) )
          i_att_content_hex    = cl_bcs_convert=>xstring_to_solix( gv_xlsx )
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
