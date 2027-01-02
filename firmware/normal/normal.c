/* Normal program (no attack) for checking CFI overhead and false alarms.
 *
 * It uses every kind of control flow that CFI checks, the way ordinary
 * C code uses them:
 *   - nested direct calls and returns        (shadow stack)
 *   - recursion (quicksort, tree sum)        (shadow stack, deep nesting)
 *   - calls through function pointers        (landing pads)
 *   - an indirect tail call                  (landing pad, no new return)
 *   - a switch compiled to a jump table      (jump through x7, exempt)
 * It returns one 32-bit answer. The same file is compiled for the host
 * computer with -DHOST, so the right answer comes from a different
 * compiler and CPU, not from the simulation itself.
 *
 * Only +, -, shifts and logic ops: the core is built without the
 * multiply/divide unit, and this avoids needing helper library calls.
 */
#include <stdint.h>

#define N 24

uint32_t data[N];

/* ---- pseudo-random numbers (xorshift, no multiply) ---- */
static uint32_t rng_state;
static uint32_t rng_next(void)
{
    uint32_t x = rng_state;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    rng_state = x;
    return x;
}

/* ---- comparison functions, called through a pointer (like qsort) ---- */
typedef int (*cmp_fn)(uint32_t, uint32_t);
int cmp_up(uint32_t a, uint32_t b)   { return a < b ? -1 : (a > b); }
int cmp_down(uint32_t a, uint32_t b) { return b < a ? -1 : (b > a); }
cmp_fn compares[2] = { cmp_up, cmp_down };   /* not const: stays indirect */

/* Recursive quicksort: recursion + an indirect call for each compare */
void quicksort(uint32_t *a, int lo, int hi, cmp_fn cmp)
{
    if (lo >= hi)
        return;
    uint32_t pivot = a[(lo + hi) >> 1];
    int i = lo, j = hi;
    while (i <= j) {
        while (cmp(a[i], pivot) < 0) i++;
        while (cmp(a[j], pivot) > 0) j--;
        if (i <= j) {
            uint32_t t = a[i]; a[i] = a[j]; a[j] = t;
            i++; j--;
        }
    }
    quicksort(a, lo, j, cmp);
    quicksort(a, i, hi, cmp);
}

/* Recursive sum over a perfect binary tree of depth d (2^d leaves) */
uint32_t tree_sum(uint32_t node, int d)
{
    if (d == 0)
        return node ^ (node >> 3);
    uint32_t left  = tree_sum(node << 1, d - 1);
    uint32_t right = tree_sum((node << 1) | 1, d - 1);
    return (left + right) ^ node;
}

/* ---- tiny "virtual machine": a switch the compiler turns into a jump table ---- */
uint32_t vm_step(int op, uint32_t acc, uint32_t arg)
{
    switch (op) {
    case 0:  return acc + arg;
    case 1:  return acc - arg;
    case 2:  return acc ^ arg;
    case 3:  return (acc << 3) | (acc >> 29);
    case 4:  return acc & ~arg;
    case 5:  return acc | (arg >> 4);
    case 6:  return acc + (acc >> 7);
    default: return ~acc;
    }
}

/* ---- handlers called through a table of pointers ---- */
typedef uint32_t (*handler_fn)(uint32_t);
uint32_t h_rotate(uint32_t x) { return (x >> 5) | (x << 27); }
uint32_t h_mix(uint32_t x)    { return x ^ (x >> 11) ^ 0x9e3779b9u; }
uint32_t h_double(uint32_t x) { return x + x + 1; }
handler_fn handlers[3] = { h_rotate, h_mix, h_double };

/* Indirect tail call: the compiler may end this with a plain jump
 * through a register, so the handler returns straight to our caller. */
uint32_t dispatch(int k, uint32_t x)
{
    return handlers[k](x);
}

/* ---- nested direct calls: main -> run_all -> checksum -> mix_word ---- */
uint32_t mix_word(uint32_t h, uint32_t w)
{
    h ^= w;
    h = (h << 7) | (h >> 25);
    return h + 0x7f4a7c15u;
}

uint32_t checksum(const uint32_t *a, int n)
{
    uint32_t h = 0x811c9dc5u;
    for (int i = 0; i < n; i++)
        h = mix_word(h, a[i]);
    return h;
}

int is_sorted(const uint32_t *a, int n, cmp_fn cmp)
{
    for (int i = 1; i < n; i++)
        if (cmp(a[i - 1], a[i]) > 0)
            return 0;
    return 1;
}

uint32_t run_all(void)
{
    uint32_t answer = 0;
    rng_state = 0x12345678u;

    for (int round = 0; round < 2; round++) {
        for (int i = 0; i < N; i++)
            data[i] = rng_next() >> 8;
        cmp_fn cmp = compares[round];
        quicksort(data, 0, N - 1, cmp);
        if (!is_sorted(data, N, cmp))
            return 0xBAD0u + round;      /* wrong answer on purpose */
        answer = mix_word(answer, checksum(data, N));
    }

    answer = mix_word(answer, tree_sum(1, 8));   /* 9 levels of recursion */

    uint32_t acc = answer;
    for (int i = 0; i < 40; i++)
        acc = vm_step((int)(rng_next() & 7), acc, data[i & 15]);
    answer = mix_word(answer, acc);

    uint32_t x = answer;
    int k = 0;
    for (int i = 0; i < 30; i++) {
        x = dispatch(k, x);
        k = (k == 2) ? 0 : k + 1;   /* 0,1,2,0,1,2,... without a divide */
    }
    answer = mix_word(answer, x);

    return answer;
}

#ifdef HOST
#include <stdio.h>
int main(void) { printf("%08x\n", (unsigned)run_all()); return 0; }
#else
int main(void) { return (int)run_all(); }
#endif
