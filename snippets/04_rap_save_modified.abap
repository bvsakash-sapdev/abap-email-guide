* Sending mail from a RAP saver class
* Behaviour definition needs: managed with additional save
* Not run on an SAP system. Replace example addresses before use.

CLASS lsc_order DEFINITION INHERITING FROM cl_abap_behavior_saver.
  PROTECTED SECTION.
    METHODS save_modified REDEFINITION.
ENDCLASS.

CLASS lsc_order IMPLEMENTATION.
  METHOD save_modified.
    LOOP AT update-order INTO DATA(ls_order)
         WHERE %control-Status = if_abap_behv=>mk-on
           AND Status = 'A'.
      TRY.
          DATA(lo_mail) = cl_bcs_mail_message=>create_instance( ).
          lo_mail->set_sender( 'noreply@example.com' ).
          lo_mail->add_recipient( 'approver@example.com' ).
          lo_mail->set_subject( |Order { ls_order-OrderId } approved| ).
          lo_mail->set_main( cl_bcs_mail_textpart=>create_text_html(
            '<p>The order has been approved.</p>' ) ).
          lo_mail->send_async( ).
        CATCH cx_bcs_mail INTO DATA(lx_mail).
          " log the error; do not stop the save
      ENDTRY.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
