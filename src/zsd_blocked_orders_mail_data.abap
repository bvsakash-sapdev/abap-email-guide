*&---------------------------------------------------------------------*
*& Include ZSD_BLOCKED_ORDERS_MAIL_DATA
*& Data: extraction from the database and block filtering
*&---------------------------------------------------------------------*

*&---------------------------------------------------------------------*
*& Selection and extraction
*&---------------------------------------------------------------------*
* Reads open sales orders (document category C, not completed) into
* gt_vbak, with their items (gt_vbap) and blocked schedule lines (gt_vbep).
* Block filtering happens later, in build_output.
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

* Works out the three block types per order and fills gt_out.
* An order is kept if it has at least one block type ticked on screen.
* Credit: status B (not approved) or C (partially released).
* Rejected items (ABGRU filled) are ignored.
* Confirm the credit rule against your credit management setup.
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

* Adds customer name and block descriptions in the logon language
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
