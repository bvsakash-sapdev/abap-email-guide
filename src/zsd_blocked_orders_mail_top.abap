*&---------------------------------------------------------------------*
*& Include ZSD_BLOCKED_ORDERS_MAIL_TOP
*& Global declarations and selection screen
*&---------------------------------------------------------------------*

* ty_vbak/vbap/vbep: only the database fields the report reads
* ty_out: one row per order; its fields are the ALV and Excel columns
TYPES: BEGIN OF ty_vbak,
         vbeln TYPE vbak-vbeln,
         erdat TYPE vbak-erdat,
         ernam TYPE vbak-ernam,
         vkorg TYPE vbak-vkorg,
         vtweg TYPE vbak-vtweg,
         spart TYPE vbak-spart,
         kunnr TYPE vbak-kunnr,
         netwr TYPE vbak-netwr,
         waerk TYPE vbak-waerk,
         cmgst TYPE vbak-cmgst,
         lifsk TYPE vbak-lifsk,
         faksk TYPE vbak-faksk,
       END OF ty_vbak,
       BEGIN OF ty_vbap,
         vbeln TYPE vbap-vbeln,
         posnr TYPE vbap-posnr,
         abgru TYPE vbap-abgru,
         faksp TYPE vbap-faksp,
       END OF ty_vbap,
       BEGIN OF ty_vbep,
         vbeln TYPE vbep-vbeln,
         posnr TYPE vbep-posnr,
         etenr TYPE vbep-etenr,
         lifsp TYPE vbep-lifsp,
       END OF ty_vbep,
       BEGIN OF ty_out,
         vbeln     TYPE vbak-vbeln,
         erdat     TYPE vbak-erdat,
         vkorg     TYPE vbak-vkorg,
         kunnr     TYPE vbak-kunnr,
         name1     TYPE kna1-name1,
         netwr     TYPE vbak-netwr,
         waerk     TYPE vbak-waerk,
         cmgst_txt TYPE c LENGTH 30,
         lifsk     TYPE vbak-lifsk,
         lifsk_txt TYPE tvlst-vtext,
         faksk     TYPE vbak-faksk,
         faksk_txt TYPE tvfst-vtext,
         ernam     TYPE vbak-ernam,
       END OF ty_out.

* gs_scr only types the select-options. gv_cnt_*: counts for the mail body.
* gv_xlsx (xstring) is used by the mail message options,
* gt_solix and gv_size (same file) by CL_BCS.
DATA: gs_scr     TYPE vbak,
      gt_vbak    TYPE STANDARD TABLE OF ty_vbak,
      gt_vbap    TYPE SORTED TABLE OF ty_vbap WITH UNIQUE KEY vbeln posnr,
      gt_vbep    TYPE SORTED TABLE OF ty_vbep WITH NON-UNIQUE KEY vbeln posnr,
      gt_out     TYPE STANDARD TABLE OF ty_out,
      gt_addr    TYPE STANDARD TABLE OF ad_smtpadr,
      gv_cnt_cr  TYPE i,
      gv_cnt_dl  TYPE i,
      gv_cnt_bl  TYPE i,
      gv_xlsx    TYPE xstring,
      gt_solix   TYPE solix_tab,
      gv_size    TYPE so_obj_len,
      gv_file    TYPE string,
      gv_subject TYPE string,
      gv_body    TYPE string.

*----------------------------------------------------------------------*
* Selection screen
*----------------------------------------------------------------------*
SELECT-OPTIONS: s_vkorg FOR gs_scr-vkorg,
                s_vbeln FOR gs_scr-vbeln,
                s_erdat FOR gs_scr-erdat.

PARAMETERS: p_cred AS CHECKBOX DEFAULT 'X',
            p_deli AS CHECKBOX DEFAULT 'X',
            p_bill AS CHECKBOX DEFAULT 'X'.

PARAMETERS: p_vari TYPE disvariant-variant,
            p_show AS CHECKBOX.

PARAMETERS: p_list TYPE so_obj_nam,
            p_send TYPE ad_smtpadr.

PARAMETERS: r_bcs  RADIOBUTTON GROUP snd DEFAULT 'X',
            r_sync RADIOBUTTON GROUP snd,
            r_asyn RADIOBUTTON GROUP snd,
            p_imm  AS CHECKBOX.

