/* Only requested by a modded console. Do not mix the diagnostic text or
 * navigation buffers into the public party snapshot. */
static int black_party_value(const BwModState *s, BwMonRef ref, u32 field, uint16_t *out)
{
    u32 value;
    if (s->party_get(ref, field, &value) != 0 || value > 0xffffu) return 0;
    *out = (uint16_t)value;
    return 1;
}

static void black_mod_party(const BwModState *s, BlackFrame *f)
{
    /* A changing or unavailable party must never look like an empty one. */
    f->mod_party_count = -1;
    if (f->party < 0 || f->party > 6) return;
    for (int i = 0; i < f->party; ++i) {
        BwMonRef ref;
        BlackPartyMon *m = &f->mod_party[i];
        if (s->party_ref((u32)i, &ref) != 0 ||
            !black_party_value(s, ref, BW_MON_FIELD_SPECIES, &m->species) ||
            !black_party_value(s, ref, BW_MON_FIELD_ITEM, &m->item) ||
            !black_party_value(s, ref, BW_MON_FIELD_LEVEL, &m->level) ||
            !black_party_value(s, ref, BW_MON_FIELD_HP, &m->hp) ||
            !black_party_value(s, ref, BW_MON_FIELD_MAX_HP, &m->max_hp) ||
            !black_party_value(s, ref, BW_MON_FIELD_IS_EGG, &m->is_egg) ||
            !black_party_value(s, ref, BW_MON_FIELD_ATK, &m->attack) ||
            !black_party_value(s, ref, BW_MON_FIELD_DEF, &m->defense) ||
            !black_party_value(s, ref, BW_MON_FIELD_SPEED, &m->speed) ||
            !black_party_value(s, ref, BW_MON_FIELD_SPATK, &m->special_attack) ||
            !black_party_value(s, ref, BW_MON_FIELD_SPDEF, &m->special_defense)) return;
        for (u32 j = 0; j < 4; ++j) {
            if (!black_party_value(s, ref, BW_MON_FIELD_MOVE1 + j, &m->moves[j]) ||
                !black_party_value(s, ref, BW_MON_FIELD_PP1 + j, &m->pp[j])) return;
        }
    }
    f->mod_party_count = f->party;
}
