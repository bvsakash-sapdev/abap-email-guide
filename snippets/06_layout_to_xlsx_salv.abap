* Build an XLSX xstring from a saved ALV layout and mail it (SALV version)
* REUSE_ALV version: 05_layout_to_xlsx.abap
* Check the file from a background run: hidden columns, order, sort, filters
* p_vari = layout name, gt_out = your output table, p_mail = recipient (TYPE ad_smtpadr)

DATA gv_xlsx TYPE xstring.

TRY.
    cl_salv_table=>factory( IMPORTING r_salv_table = DATA(lo_salv)
                            CHANGING  t_table      = gt_out ).

    DATA(lo_layout) = lo_salv->get_layout( ).
    lo_layout->set_key( VALUE salv_s_layout_key( report = sy-repid ) ).
    IF p_vari IS NOT INITIAL.
      lo_layout->set_initial_layout( p_vari ).
    ENDIF.

    gv_xlsx = lo_salv->to_xml( xml_type = if_salv_bs_xml=>c_type_xlsx ).

* Send the file with CL_BCS
    DATA(lo_send) = cl_bcs=>create_persistent( ).

    DATA(lo_doc) = cl_document_bcs=>create_document(
      i_type    = 'RAW'
      i_text    = VALUE soli_tab( ( line = 'Please find the report attached.' ) )
      i_subject = 'Report output' ).

    lo_doc->add_attachment(
      i_attachment_type    = 'BIN'
      i_attachment_subject = 'Report.xlsx'
      i_attachment_size    = CONV #( xstrlen( gv_xlsx ) )
      i_att_content_hex    = cl_bcs_convert=>xstring_to_solix( gv_xlsx )
      i_attachment_header  = VALUE soli_tab( ( line = '&SO_FILENAME=Report.xlsx' ) ) ).

    lo_send->set_document( lo_doc ).
    lo_send->add_recipient(
      cl_cam_address_bcs=>create_internet_address( p_mail ) ).
    lo_send->send( ).
    COMMIT WORK.

  CATCH cx_salv_msg INTO DATA(lx_salv).
    MESSAGE lx_salv->get_text( ) TYPE 'E'.
  CATCH cx_bcs INTO DATA(lx_bcs).
    ROLLBACK WORK.
    MESSAGE lx_bcs->get_text( ) TYPE 'E'.
ENDTRY.
