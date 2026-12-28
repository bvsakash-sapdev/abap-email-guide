* Build an XLSX xstring from a saved ALV layout
* Extract from the blocked orders report: needs its types and global data
* Not run on an SAP system. Replace example addresses before use.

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
