#define OUTPUT_PORT (*(volatile unsigned int *)0x10000000)
static void put_char(char c) { OUTPUT_PORT = (unsigned int)c; }
static void put_string(const char *s) { while (*s) { put_char(*s); s++; } }
int main(void) { put_string("Hello from PicoRV32\n"); return 0; }
