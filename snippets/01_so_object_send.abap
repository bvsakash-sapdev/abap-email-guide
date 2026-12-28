* SO_OBJECT_SEND (legacy, not released by SAP)
* Not run on an SAP system. Replace example addresses before use.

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
