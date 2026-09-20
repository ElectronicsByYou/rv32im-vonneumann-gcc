#define BUTTON_INPUT (*((volatile unsigned int*)0x00010000))
#define LED_COL(i)   (*((volatile unsigned int*)(0x00010004 + (i)*4)))
#define COUNTER      (*((volatile unsigned int*)0x0001002C))
#define TTY_OUT      (*((volatile unsigned char*)0x00010030))

volatile unsigned int col_bits[10];
volatile int cur_piece;
volatile int cur_rot;
volatile int ref_col;
volatile int ref_row;
volatile int game_over;
volatile unsigned int score;
volatile unsigned int high_score;
volatile unsigned int piece_count;
volatile unsigned int attempt = 1;

const signed char shapes[7][4][4][2] = {
    { {{0,0},{0,1},{0,2},{0,3}}, {{0,0},{1,0},{2,0},{3,0}},
      {{0,0},{0,1},{0,2},{0,3}}, {{0,0},{1,0},{2,0},{3,0}} },
    { {{0,0},{1,0},{0,1},{1,1}}, {{0,0},{1,0},{0,1},{1,1}},
      {{0,0},{1,0},{0,1},{1,1}}, {{0,0},{1,0},{0,1},{1,1}} },
    { {{1,0},{0,1},{1,1},{2,1}}, {{0,0},{0,1},{1,1},{0,2}},
      {{0,0},{1,0},{2,0},{1,1}}, {{1,0},{0,1},{1,1},{1,2}} },
    { {{1,0},{2,0},{0,1},{1,1}}, {{0,0},{0,1},{1,1},{1,2}},
      {{1,0},{2,0},{0,1},{1,1}}, {{0,0},{0,1},{1,1},{1,2}} },
    { {{0,0},{1,0},{1,1},{2,1}}, {{1,0},{0,1},{1,1},{0,2}},
      {{0,0},{1,0},{1,1},{2,1}}, {{1,0},{0,1},{1,1},{0,2}} },
    { {{0,0},{0,1},{1,1},{2,1}}, {{0,0},{1,0},{0,1},{0,2}},
      {{0,0},{1,0},{2,0},{2,1}}, {{1,0},{1,1},{0,2},{1,2}} },
    { {{2,0},{0,1},{1,1},{2,1}}, {{0,0},{0,1},{0,2},{1,2}},
      {{0,0},{1,0},{2,0},{0,1}}, {{0,0},{1,0},{1,1},{1,2}} },
};

void putchar_tty(char c) { TTY_OUT = c; }
void print(const char *s) { while (*s) { putchar_tty(*s); s++; } }
void print_uint(unsigned int n) {
    char buf[11];
    int i = 0;
    if (n == 0) { putchar_tty('0'); return; }
    while (n > 0) { buf[i++] = '0' + (n % 10); n /= 10; }
    while (i > 0) putchar_tty(buf[--i]);
}

int cell_col(int piece, int rot, int i, int rc) { return rc + shapes[piece][rot][i][0]; }
int cell_row(int piece, int rot, int i, int rr) { return rr - shapes[piece][rot][i][1]; }

int piece_fits(int piece, int rot, int rc, int rr) {
    int i, c, r;
    for (i = 0; i < 4; i++) {
        c = cell_col(piece, rot, i, rc);
        r = cell_row(piece, rot, i, rr);
        if (c < 0 || c > 9) return 0;
        if (r < 0) return 0;
        if (col_bits[c] & (1u << r)) return 0;
    }
    return 1;
}

void redraw_piece(int piece, int rot, int rc, int rr) {
    unsigned int mask[10];
    int i, c;
    for (c = 0; c < 10; c++) mask[c] = 0;
    for (i = 0; i < 4; i++) {
        c = cell_col(piece, rot, i, rc);
        mask[c] |= (1u << cell_row(piece, rot, i, rr));
    }
    for (i = 0; i < 4; i++) {
        c = cell_col(piece, rot, i, rc);
        LED_COL(c) = col_bits[c] | mask[c];
    }
}

void clear_piece(int piece, int rot, int rc, int rr) {
    int i, c;
    for (i = 0; i < 4; i++) {
        c = cell_col(piece, rot, i, rc);
        LED_COL(c) = col_bits[c];
    }
}

int clear_full_lines(void) {
    int r, c;
    int changed = 1;
    int lines_cleared = 0;
    unsigned int full_rows;
    unsigned int below, above;

    while (changed) {
        changed = 0;
        full_rows = 0xFFFFF;
        for (c = 0; c < 10; c++) full_rows &= col_bits[c];
        for (r = 0; r < 20; r++) {
            if (full_rows & (1u << r)) {
                for (c = 0; c < 10; c++) {
                    below = col_bits[c] & ((1u << r) - 1);
                    above = (col_bits[c] >> (r + 1)) << r;
                    col_bits[c] = below | above;
                }
                changed = 1;
                lines_cleared++;
                break;
            }
        }
    }
    for (c = 0; c < 10; c++) LED_COL(c) = col_bits[c];
    return lines_cleared;
}

void spawn_piece(void) {
    unsigned int seed = COUNTER;
    cur_piece = seed % 7;
    cur_rot = 0;
    ref_col = 4;
    ref_row = 19;

    if (!piece_fits(cur_piece, cur_rot, ref_col, ref_row)) {
        game_over = 1;
        print("GAME OVER - Pieces: ");
        print_uint(piece_count);
        print(" - Score: ");
        print_uint(score);
        print("\n");
        if (score > high_score) {
            high_score = score;
            print("NOUVEAU RECORD !\n");
        } else {
            print("Record actuel: ");
            print_uint(high_score);
            print("\n");
        }
        print("(HAUT pour rejouer)\n\n");
        return;
    }
    piece_count = piece_count + 1;
    redraw_piece(cur_piece, cur_rot, ref_col, ref_row);
}

void reset_board(void) {
    int c;
    for (c = 0; c < 10; c++) { col_bits[c] = 0; LED_COL(c) = 0; }
    score = 0;
    piece_count = 0;
    game_over = 0;
    attempt = attempt + 1;
    print("=== TETRIS - Tentative ");
    print_uint(attempt);
    print(" ===\n");
}

void lock_piece(void) {
    int i, c, r, lines;
    for (i = 0; i < 4; i++) {
        c = cell_col(cur_piece, cur_rot, i, ref_col);
        r = cell_row(cur_piece, cur_rot, i, ref_row);
        col_bits[c] |= (1u << r);
    }
    lines = clear_full_lines();
    if (lines > 0) {
        score = score + (lines * lines * 10);
        print("Score: ");
        print_uint(score);
        print("\n");
    }
    spawn_piece();
}

void fall_step(void) {
    if (game_over) return;
    if (piece_fits(cur_piece, cur_rot, ref_col, ref_row - 1)) {
        clear_piece(cur_piece, cur_rot, ref_col, ref_row);
        ref_row = ref_row - 1;
        redraw_piece(cur_piece, cur_rot, ref_col, ref_row);
    } else {
        lock_piece();
    }
}

void move_side(int dcol) {
    if (game_over) return;
    if (piece_fits(cur_piece, cur_rot, ref_col + dcol, ref_row)) {
        clear_piece(cur_piece, cur_rot, ref_col, ref_row);
        ref_col = ref_col + dcol;
        redraw_piece(cur_piece, cur_rot, ref_col, ref_row);
    }
}

void rotate_piece(void) {
    int new_rot;
    if (game_over) return;
    new_rot = (cur_rot + 1) % 4;
    if (piece_fits(cur_piece, new_rot, ref_col, ref_row)) {
        clear_piece(cur_piece, cur_rot, ref_col, ref_row);
        cur_rot = new_rot;
        redraw_piece(cur_piece, cur_rot, ref_col, ref_row);
    }
}

void __attribute__((interrupt)) isr_handler(void) {
    unsigned int cause;
    asm volatile("csrr %0, mcause" : "=r"(cause));

    if (cause == 0x8000000BU) {
        unsigned int buttons = BUTTON_INPUT;
        if (game_over) {
            if (buttons & 0x4) {          /* HAUT pendant Game Over -> relance */
                reset_board();
                spawn_piece();
            }
            return;
        }
        if (buttons & 0x1) move_side(-1);
        if (buttons & 0x2) move_side(1);
        if (buttons & 0x4) rotate_piece();
        if (buttons & 0x8) fall_step();
    }
    else if (cause == 0x80000007U) {
        if (!game_over) fall_step();
    }
}

int main(void) {
    print("=== TETRIS - Tentative 1 ===\n");
    spawn_piece();

    unsigned int isr_addr = (unsigned int)&isr_handler;
    asm volatile("csrw mtvec, %0" :: "r"(isr_addr));

    unsigned int mie_val = 0x880;
    asm volatile("csrs mie, %0" :: "r"(mie_val));

    unsigned int mstatus_val = 8;
    asm volatile("csrs mstatus, %0" :: "r"(mstatus_val));

    while (1) {
    }
    return 0;
}
