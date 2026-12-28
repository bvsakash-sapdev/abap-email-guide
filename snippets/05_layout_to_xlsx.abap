* Build an .xls file from a saved ALV layout (REUSE_ALV only) and mail it
* Tab-delimited text: string -> xstring -> solix -> CL_BCS attachment
* Extract from the blocked orders report: needs its types and global data
*   (gt_out, p_vari, gt_fcat, gt_sort, gt_addr, gv_subject, gv_body)
* Not run on an SAP system.

DATA gv_xls TYPE xstring.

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

FORM build_excel.
  DATA: lt_cols  TYPE slis_t_fieldcat_alv,
        lt_order TYPE abap_sortorder_tab,
        lt_lines TYPE string_table,
        lv_line  TYPE string,
        lv_type  TYPE c LENGTH 1,
        lv_value TYPE string,
        lv_tab   TYPE string.

  lv_tab = cl_abap_char_utilities=>horizontal_tab.

* 1. Columns: visible fields of the layout, in layout order
  lt_cols = gt_fcat.
  DELETE lt_cols WHERE no_out IS NOT INITIAL OR tech IS NOT INITIAL.
  SORT lt_cols BY col_pos.

* 2. Rows: sort order saved in the layout
  DATA(lt_sort) = gt_sort.
  SORT lt_sort BY spos.
  LOOP AT lt_sort INTO DATA(ls_sort).
    APPEND VALUE #( name       = ls_sort-fieldname
                    descending = ls_sort-down ) TO lt_order.
  ENDLOOP.
  IF lt_order IS NOT INITIAL.
    SORT gt_out BY (lt_order).
  ENDIF.

* 3. Heading line
  LOOP AT lt_cols INTO DATA(ls_col).
    IF sy-tabix > 1.
      lv_line = lv_line && lv_tab.
    ENDIF.
    lv_value = ls_col-seltext_l.
    PERFORM clean_value CHANGING lv_value.
    lv_line = lv_line && lv_value.
  ENDLOOP.
  APPEND lv_line TO lt_lines.

* 4. One line per row, fields in layout order
  LOOP AT gt_out INTO DATA(ls_out).
    CLEAR lv_line.
    LOOP AT lt_cols INTO ls_col.
      IF sy-tabix > 1.
        lv_line = lv_line && lv_tab.
      ENDIF.

      CLEAR lv_value.
      ASSIGN COMPONENT ls_col-fieldname OF STRUCTURE ls_out
             TO FIELD-SYMBOL(<lv_field>).
      IF sy-subrc = 0.
        DESCRIBE FIELD <lv_field> TYPE lv_type.
        IF lv_type = 'D'.
          IF <lv_field> IS NOT INITIAL.
            lv_value = |{ <lv_field> DATE = USER }|.
          ENDIF.
        ELSEIF lv_type = 'P'.
          lv_value = |{ <lv_field> }|.
        ELSEIF ls_col-fieldname = 'VBELN' OR ls_col-fieldname = 'KUNNR'.
          lv_value = |{ <lv_field> ALPHA = OUT }|.
        ELSE.
          lv_value = <lv_field>.
        ENDIF.
      ENDIF.

      PERFORM clean_value CHANGING lv_value.
      lv_line = lv_line && lv_value.
    ENDLOOP.
    APPEND lv_line TO lt_lines.
  ENDLOOP.

* 5. Table of lines -> one string -> xstring (UTF-16LE with BOM)
  DATA(lv_string) = concat_lines_of( table = lt_lines
                                     sep   = cl_abap_char_utilities=>cr_lf ).

  DATA(lv_data) = cl_abap_codepage=>convert_to( source   = lv_string
                                                codepage = `UTF-16LE` ).
  CONCATENATE cl_abap_char_utilities=>byte_order_mark_little lv_data
         INTO gv_xls IN BYTE MODE.
ENDFORM.

* Tabs and line breaks inside a value would shift columns and rows
FORM clean_value CHANGING cv_value TYPE string.
  REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>cr_lf
          IN cv_value WITH ` `.
  REPLACE ALL OCCURRENCES OF REGEX '[[:cntrl:]]' IN cv_value WITH ` `.
  REPLACE ALL OCCURRENCES OF `"` IN cv_value WITH `'`.
ENDFORM.

* 6. xstring -> solix -> CL_BCS attachment
FORM send_cl_bcs.
  TRY.
      DATA(lo_send) = cl_bcs=>create_persistent( ).

      DATA(lo_doc) = cl_document_bcs=>create_document(
        i_type    = 'HTM'
        i_text    = cl_bcs_convert=>string_to_soli( gv_body )
        i_subject = CONV #( gv_subject ) ).

      DATA(lt_solix) = cl_bcs_convert=>xstring_to_solix( gv_xls ).

      lo_doc->add_attachment(
        i_attachment_type    = 'XLS'
        i_attachment_subject = 'Blocked_Orders'
        i_attachment_size    = CONV #( xstrlen( gv_xls ) )
        i_att_content_hex    = lt_solix
        i_attachment_header  = VALUE soli_tab(
          ( line = '&SO_FILENAME=Blocked_Orders.xls' ) ) ).

      lo_send->set_document( lo_doc ).
      LOOP AT gt_addr INTO DATA(lv_addr).
        lo_send->add_recipient(
          cl_cam_address_bcs=>create_internet_address( lv_addr ) ).
      ENDLOOP.

      lo_send->send( ).
      COMMIT WORK.
    CATCH cx_bcs INTO DATA(lx_bcs).
      ROLLBACK WORK.
      MESSAGE |Mail failed: { lx_bcs->get_text( ) }| TYPE 'E'.
  ENDTRY.
ENDFORM.
