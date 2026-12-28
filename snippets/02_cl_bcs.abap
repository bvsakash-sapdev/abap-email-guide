* CL_BCS
* Not run on an SAP system. Replace example addresses before use.

TRY.
    DATA(lo_send) = cl_bcs=>create_persistent( ).

    DATA(lo_doc) = cl_document_bcs=>create_document(
      i_type    = 'HTM'
      i_text    = VALUE bcsy_text( ( line = '<p>Hello from ABAP</p>' ) )
      i_subject = 'Test mail' ).

    lo_send->set_document( lo_doc ).
    lo_send->add_recipient(
      cl_cam_address_bcs=>create_internet_address( 'user@example.com' ) ).

    " Optional: do not wait for the send job
    lo_send->set_send_immediately( abap_true ).

    lo_send->send( ).
    COMMIT WORK.
  CATCH cx_bcs INTO DATA(lx_bcs).
    MESSAGE lx_bcs->get_text( ) TYPE 'I'.
ENDTRY.
