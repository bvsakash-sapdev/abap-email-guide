*&---------------------------------------------------------------------*
*& Include ZSD_BLOCKED_ORDERS_MAIL_ALV
*& Layout, ALV display and Excel (SALV)
*&---------------------------------------------------------------------*

FORM f4_layout.
  DATA(ls_layout) = cl_salv_layout_service=>f4_layouts(
    s_key    = VALUE salv_s_layout_key( report = sy-repid )
    restrict = if_salv_c_layout=>restrict_none ).
  IF ls_layout-layout IS NOT INITIAL.
    p_vari = ls_layout-layout.
  ENDIF.
ENDFORM.

* Only global layouts (starting with /) that exist for this report
FORM check_layout.
  CHECK p_vari IS NOT INITIAL.

  IF p_vari(1) <> '/'.
    MESSAGE 'Use a global layout (name starts with /)' TYPE 'E'.
  ENDIF.

  DATA(lt_layouts) = cl_salv_layout_service=>get_layouts(
    s_key    = VALUE salv_s_layout_key( report = sy-repid )
    restrict = if_salv_c_layout=>restrict_none ).
  IF NOT line_exists( lt_layouts[ layout = p_vari ] ).
    MESSAGE |Layout { p_vari } does not exist| TYPE 'E'.
  ENDIF.
ENDFORM.

* One SALV object for both the screen and the Excel file
FORM create_salv CHANGING co_salv TYPE REF TO cl_salv_table.
  TRY.
      cl_salv_table=>factory( IMPORTING r_salv_table = co_salv
                              CHANGING  t_table      = gt_out ).

      PERFORM set_heading USING co_salv 'CMGST_TXT' 'Credit status'.
      PERFORM set_heading USING co_salv 'LIFSK_TXT' 'Delivery block text'.
      PERFORM set_heading USING co_salv 'FAKSK_TXT' 'Billing block text'.

      CAST cl_salv_column_table( co_salv->get_columns( )->get_column( 'NETWR' )
                               )->set_currency_column( 'WAERK' ).

      DATA(lo_layout) = co_salv->get_layout( ).
      lo_layout->set_key( VALUE salv_s_layout_key( report = sy-repid ) ).
      lo_layout->set_save_restriction( if_salv_c_layout=>restrict_none ).
      IF p_vari IS NOT INITIAL.
        lo_layout->set_initial_layout( p_vari ).
      ENDIF.
    CATCH cx_salv_msg cx_salv_not_found cx_salv_data_error INTO DATA(lx_salv).
      MESSAGE |ALV setup failed: { lx_salv->get_text( ) }| TYPE 'E'.
  ENDTRY.
ENDFORM.

* Sets short, medium and long column titles to the same heading
FORM set_heading USING po_salv TYPE REF TO cl_salv_table
                       pv_name TYPE clike
                       pv_text TYPE clike
                 RAISING cx_salv_not_found.
  DATA(lo_column) = po_salv->get_columns( )->get_column( CONV #( pv_name ) ).
  lo_column->set_long_text( CONV #( pv_text ) ).
  lo_column->set_medium_text( CONV #( pv_text ) ).
  lo_column->set_short_text( CONV #( pv_text ) ).
ENDFORM.

* Display only: use this to create and save layouts
FORM display_alv.
  DATA lo_salv TYPE REF TO cl_salv_table.

  PERFORM create_salv CHANGING lo_salv.
  lo_salv->get_functions( )->set_all( ).
  lo_salv->display( ).
ENDFORM.

* Turns the SALV table into XLSX in memory (nothing shown or saved),
* then converts it to the binary table and size that CL_BCS needs.
* Not yet tested: that a layout is honoured in a background run.
FORM build_excel.
  DATA lo_salv TYPE REF TO cl_salv_table.

  PERFORM create_salv CHANGING lo_salv.
  gv_xlsx  = lo_salv->to_xml( xml_type = if_salv_bs_xml=>c_type_xlsx ).
  gt_solix = cl_bcs_convert=>xstring_to_solix( gv_xlsx ).
  gv_size  = xstrlen( gv_xlsx ).
ENDFORM.
