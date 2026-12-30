/* Only the visible battle positions. Use the same view as the HP plates,
 * including the species shown by Illusion. Never copy an opponent's moves. */
static void black_mod_battle(Bt *b, BlackFrame *f)
{
    f->mod_battle_count = 0;
    f->mod_battle_chooser = -1;
    if (!b || !gptr_ok(b->main) || !gptr_ok(b->core) || b->rule < 0 || b->rule > 3) return;
    const int last = b->rule == 0 ? 3 : b->rule == 1 ? 5 : 7;
    const u8 *chooser = b->in ? rdp(b->core, 0xBC) : NULL;
    for (int slot = 2; slot <= last; ++slot) {
        u8 *poke = bt_poke_at_view(b, slot);
        if (!poke || !bw_ds_game_ptr(poke + 0x141)) continue;
        MonView v;
        bt_mon_view(poke, &v);
        if (v.species < 1 || v.species > 649 || v.level < 1 || v.level > 100 ||
            v.maxhp < 1 || v.hp < 0 || v.hp > v.maxhp) continue;
        struct BlackBattleMon *m = &f->mod_battle[f->mod_battle_count++];
        m->slot = (uint16_t)slot;
        m->species = (uint16_t)v.species;
        m->level = (uint16_t)v.level;
        m->hp = (uint16_t)v.hp;
        m->max_hp = (uint16_t)v.maxhp;
        if (slot & 1) continue;
        if (poke == chooser) f->mod_battle_chooser = slot;
        for (int j = 0; j < 4; ++j) {
            /* The move menu uses the replacement while the slot is copied. */
            const u8 *move = poke + 0x104 + 14 * j;
            if (move[12]) move += 6;
            uint16_t id = rd16(move, 0);
            if (id < 1 || id > 559 || !move[3] || move[2] > move[3]) continue;
            m->moves[j] = id;
            m->pp[j] = move[2];
            m->max_pp[j] = move[3];
        }
    }
}
