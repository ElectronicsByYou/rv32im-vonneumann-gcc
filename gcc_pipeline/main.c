#define TTY_OUT (*((volatile unsigned char*)0x00010030))

volatile float result_float;
volatile unsigned int result_array_sum;
volatile unsigned int result_recursive_factorial;

void putchar_tty(char c) {
    TTY_OUT = c;
}

void print(const char *s) {
    while (*s) {
        putchar_tty(*s);
        s++;
    }
}

void print_uint(unsigned int n) {
    char buf[11];
    int i = 0;
    if (n == 0) { putchar_tty('0'); return; }
    while (n > 0) {
        buf[i++] = '0' + (n % 10);
        n /= 10;
    }
    while (i > 0) putchar_tty(buf[--i]);
}

unsigned int factorial_recursive(unsigned int n) {
    if (n <= 1) return 1;
    return n * factorial_recursive(n - 1);
}

int main(void) {
    result_recursive_factorial = factorial_recursive(5);
    print("factorial_recursive(5) = ");
    print_uint(result_recursive_factorial);
    print("\n");

    unsigned int arr[5] = {10, 20, 30, 40, 50};
    unsigned int sum = 0;
    int i;
    for (i = 0; i < 5; i++) {
        sum += arr[i];
    }
    result_array_sum = sum;
    print("array_sum = ");
    print_uint(result_array_sum);
    print("\n");

    float a = 3.5f;
    float b = 2.0f;
    result_float = a * b + 1.0f;

    return 0;
}
