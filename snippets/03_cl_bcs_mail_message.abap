* CL_BCS_MAIL_MESSAGE, send and send_async
* Not run on an SAP system. Replace example addresses before use.

TRY.
    DATA(lo_mail) = cl_bcs_mail_message=>create_instance( ).
    lo_mail->set_sender( 'noreply@example.com' ).
    lo_mail->add_recipient( 'user@example.com' ).
    lo_mail->set_subject( 'Test mail' ).
    lo_mail->set_main( cl_bcs_mail_textpart=>create_text_html(
      '<p>Hello from ABAP</p>' ) ).

    " Synchronous
    lo_mail->send( ).

    " Asynchronous (use instead of send)
    " lo_mail->send_async( ).
    " COMMIT WORK.   " classic programs only, not in RAP
  CATCH cx_bcs_mail INTO DATA(lx_mail).
    " log lx_mail->get_text( )
ENDTRY.
