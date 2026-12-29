# Sending email from ABAP

## 1. Which option to use

| Option | Use it when | ECC | S/4HANA | ABAP Cloud |
|---|---|---|---|---|
| `SO_OBJECT_SEND` | Only to maintain old code | Yes | Classic ABAP only | No |
| `CL_BCS` | New code on ECC, or classic ABAP on S/4HANA | Yes | Yes | No |
| `CL_BCS_MAIL_MESSAGE` | New code on S/4HANA, RAP, ABAP Cloud | No | Newer releases (around 2022 onwards) | Yes |

Check in `SE24`, `SE37` or ADT that the object exists in your release.

## 2. Synchronous or asynchronous

| API | Behaviour | `COMMIT WORK` |
|---|---|---|
| `SO_OBJECT_SEND` | Queued through SAPconnect | Required |
| `CL_BCS`, default | Queued, sent by the send job (`RSCONN01`) | Required |
| `CL_BCS` with `set_send_immediately( abap_true )` | Sent right after the commit, without waiting for the job | Required |
| `CL_BCS_MAIL_MESSAGE` `send( )` | Synchronous: the program waits for the mail server | Not needed to send |
| `CL_BCS_MAIL_MESSAGE` `send_async( )` | Background process | Required, or the mail stays in *Waiting* |

**Use `send_async( )` when:**
- you are in RAP or any other transactional logic
- the mail must go only if the data is committed
- the user should not wait for the mail server

**Use `send( )` when:**
- you are outside a transaction, for example in a test class or background job
- you need the send status immediately

In RAP, never write `COMMIT WORK` yourself. The framework does it.

## 3. Code snippets

Replace the example addresses with your own.

### 3.1 SO_OBJECT_SEND (legacy)

SAP has not released this function module for customer development. Do not use it for new code. Check the interface in `SE37`.

```abap
DATA: ls_header    TYPE sood1,
      lt_content   TYPE STANDARD TABLE OF soli,
      lt_receivers TYPE STANDARD TABLE OF soos1.

ls_header-objla  = sy-langu.
ls_header-objnam = 'MAIL'.
ls_header-objdes = 'Test mail'.

APPEND VALUE #( line = 'Hello from ABAP' ) TO lt_content.

APPEND VALUE #( recextnam = 'user@example.com'
                recesc    = 'E'
                sndart    = 'INT'
                sndpri    = '1' ) TO lt_receivers.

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
```

### 3.2 CL_BCS

```abap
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
```

### 3.3 CL_BCS_MAIL_MESSAGE

```abap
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
```

### 3.4 Standard SAP example programs

SAP delivers sample reports for `CL_BCS`. Display them in `SE38` or `SE80`.

| Program | What to look at it for |
|---|---|
| `BCS_EXAMPLE_1` to `BCS_EXAMPLE_8` | The set of `CL_BCS` examples. Search `BCS_EXAMPLE*` to see which exist in your system, and read each header comment |
| `BCS_EXAMPLE_5` | Mail with a text body and a Word attachment |
| `BCS_EXAMPLE_7` | Useful when sending a spreadsheet (XLS) attachment |

These cover `CL_BCS` only, not `CL_BCS_MAIL_MESSAGE`. Run them only in a development system, with your own address as the recipient.

## 4. Where to write mail code in RAP

| Place | Send mail here? | Reason |
|---|---|---|
| Validations, determinations, actions (interaction phase) | No | The user may not save, and the logic can run more than once |
| `save_modified` (managed with additional or unmanaged save) | Yes | Runs during save, inside the transaction |
| `save` method of the saver class (unmanaged BO) | Yes | Same reason |
| Local event handler for a RAP business event | Yes, for loose coupling | The event is raised in the save phase and handled after commit |

In the first two save options, use `send_async( )`.

### Example: send a mail when an order is approved

The action only changes the status. The mail is sent during save.
`Order`, `OrderId`, `Status` and the value `'A'` are placeholders.

Behavior definition:

```abap
managed with additional save implementation in class zbp_i_order unique;
```

Saver class:

```abap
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
```

## 5. Setup and troubleshooting

| Item | Where |
|---|---|
| SMTP setup for classic sending | `SCOT` |
| Send job | `RSCONN01` |
| Classic send log | `SOST` |
| Status for `CL_BCS_MAIL_MESSAGE` | Fiori app *Monitor Email Transmissions* |
| Error "No technical configuration could be determined for this API" | Ask Basis to check `SBCS_MAIL_CONFIGSMTP` |
| SAP BTP, ABAP environment | Mail server through Cloud Connector, or a public SMTP server |

The code snippets have not been run on an SAP system. Syntax check and test them in development first.

## 6. Standard RAP apps: other ways to send email

In a standard app such as Manage Sales Orders, you cannot edit SAP's save sequence, so the `save_modified` approach in section 4 is for your own business objects. For standard objects, use one of these:

| Option | Use it when | Code |
|---|---|---|
| Output management | The customer gets an order confirmation | Little or none |
| RAP business event | An internal team gets a custom email | ABAP |
| Classic workflow | You need recipient rules, tasks or escalation | Low to medium |
| Event Mesh + SAP BTP | The email is handled outside S/4HANA | BTP setup |

In a business event handler, call `cl_abap_tx=>save( )` before sending, and do not write `COMMIT WORK`.

If the mail must go for all channels (Fiori, `VA01`, APIs), test each channel before relying on the business event.

### Refer this

For the design and code of each option in this standard scenario (sales order creation), refer to:
[HANA Cookbook: Send email requirement](https://github.com/bvsakash-sapdev/hana-cookbook/blob/main/requirements/Send_email/02-approach.md)

## 7. References

- [SAP Help: Sending Mails Using SMTP (ABAP Cloud)](https://help.sap.com/docs/abap-cloud/abap-integration-connectivity/sending-mails-using-smtp?locale=en-US)
