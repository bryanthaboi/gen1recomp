/* Included by frame.inc. These upper-LCD menus are outside the field
 * script's normal list event. Expose their visible rows to Single.choice
 * so a tap moves the real cursor before confirming with A. */
extern const u8 *ui_shop_task_now(void);

static void black_touch_window(BlackFrame *f, const u8 *win, u32 offset, u32 height,
                               u32 count, u32 rows, u32 scroll, u32 cursor) {
    if (!win || (rd16(win, 0) & 0x7FFF) != 0x7FB2) return;
    /* Geonet puts the 3D engine on the touch LCD, so its upper menu
     * windows use the other engine's BG2. */
    if (f->overlay == 219 ? win[2] != 6 : win[2] >= 4) return;
    if (!count || count > 255 || !rows || rows > 24 || cursor >= rows || scroll + rows > count) return;
    if (!win[5] || win[3] + win[5] > 32 || !height || win[4] + offset + height > 24) return;
    f->choice_x = win[3];
    f->choice_y = (u8)(win[4] + offset);
    f->choice_w = win[5];
    f->choice_h = (u8)height;
    f->choice_count = (u8)count;
    f->choice_rows = (u8)rows;
    f->choice_scroll = (u8)scroll;
    f->choice_cursor = (u8)cursor;
}

static void black_touch_list(BlackFrame *f, u8 *list) {
    if (!list || !BMP_MENULIST_GetPos) return;
    /* BmpMenuList. Match GetRowY, including the margin above row zero.
     * The Y menu's window is 12 tiles high even for only two entries. */
    u32 count = rd16(list, 0x10), rows = rd16(list, 0x12);
    u32 origin = list[0x17] & 15;
    u32 step = rd16(list, 0x22) + ((rd16(list, 0x1A) >> 3) & 15);
    u16 scroll = 0, cursor = 0;
    BMP_MENULIST_GetPos(list, &scroll, &cursor);
    const u8 *win = rdp(list, 0x0C);
    /* Geonet sizes each window for its visible rows. Its font's
     * 15-pixel pitch would drop most of Cancel if rounded down to tiles. */
    if (win && f->overlay == 219) {
        black_touch_window(f, win, 0, win[6], count, rows, scroll, cursor);
        return;
    }
    black_touch_window(f, win, origin >> 3, (rows * step) >> 3,
                       count, rows, scroll, cursor);
}

static void black_touch_yesno(BlackFrame *f, const u8 *menu) {
    /* BMP_MENU_CreateYesNo uses two lines in a four-tile window. */
    f->flags |= BLACK_FIELD_CHOICE;
    if (menu)
        black_touch_window(f, rdp(menu, 4), 0, 4, 2, 2, 0, menu[0x2D]);
}

static void black_app_touch(BlackFrame *f, const void *proc) {
    if (f->overlay == 219) {
        /* BeaconDetailWork. The globe takes the pen directly. Only the
         * list and confirmation states own live upper-screen menus. */
        const u8 *work = ui_proc_work(proc, 219);
        if (!work) return;
        switch (f->sub) {
        case 4: case 9: case 12:
            f->flags |= BLACK_FIELD_CHOICE;
            black_touch_list(f, rdp(work, 0xC04C));
            break;
        case 6: case 15:
            black_touch_yesno(f, rdp(work, 0xC054));
            break;
        }
        return;
    }
    if (f->overlay != 215) return;
    /* EggDemoWork.dialogState is 1 only while the nickname question
     * accepts input. ProcessYesNo frees bmpMenu when it gets an answer. */
    const u8 *work = ui_proc_work(proc, 215);
    if (!work) return;
    if (rd32(work, 0x20) == 1)
        black_touch_yesno(f, rdp(work, 0x78));
    /* Yes starts the keyboard in a private child process. */
    else if (rd32(work, 0x10) == 15 && bw_overlay_is_loaded(194))
        f->sub = 194;
}

static void black_field_touch(BlackFrame *f, const FieldNow *field) {
    if (f->flags & BLACK_FIELD_CHOICE) return;
    if (f->flags & BLACK_FIELD_SHORTCUT) {
        const u8 *menu = field_shortcut_now(field);
        /* During slide-in/out an empty hit area suppresses stray A taps. */
        f->flags |= BLACK_FIELD_CHOICE;
        if (menu && rd16(menu, 0x70) == 3)
            black_touch_list(f, rdp(menu, 4));
        return;
    }
    if (!(f->flags & BLACK_EVENT)) return;
    const u8 *task = ui_shop_task_now();
    if (!task || task[0] != 4) return;
    /* ShopTask.shop starts at +8. Never inspect a menu after its
     * polling state ends. Quantity entry has its own native controls. */
    if (task[8] == 1) {
        f->flags |= BLACK_FIELD_CHOICE;
        black_touch_list(f, rdp(task, 0x1AC));
    } else if (task[8] == 7) {
        black_touch_yesno(f, rdp(task, 0x18C));
    }
}
