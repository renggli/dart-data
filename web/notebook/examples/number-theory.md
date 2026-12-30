# Number Theory, Primes & Combinatorics

Explore integer prime factorization, divisibility, exact rational reconstruction, and combinatorial closed forms.

## Interactive Integer Factorization & Primality

Enter any integer $n$ to inspect its prime factorization and primality status live:

```math
n := input(2520, label: 'integer n')
```

```math
factor(n)
```

```math
isprime(n)
```

## Divisibility, Modular Arithmetic & Rationals

```math
gcd(840, 1260, 1512)
```

```math
lcm(18, 24, 30)
```

```math
mod(2^10, 97)
```

```math
exact(0.375 * x + 1.25)
```

Here $gcd(840, 1260, 1512)$ = {{r[4]}}, $lcm(18, 24, 30)$ = {{r[5]}}, while for {{r[1]}} we obtain prime factorization {{r[2]}} and primality {{r[3]}}.

## Algebraic Golden Ratio & Combinatorics

Solve the golden ratio quadratic $phi^2 - phi - 1 = 0$ exactly:

```math
solve(phi^2 - phi - 1 = 0, phi)
```

Compute exact binomial coefficients and compare logarithmic growth of $ln(x!)$ against Stirling's asymptotic approximation on `1..12`:

```math
binomial(12, 5)
```

```math
plot([ln(gamma(x + 1)), x * ln(x) - x + 1/2 * ln(2 * pi * x)], x, x: 1..12, title: 'Log-Factorial vs. Stirling Approximation')
```

## Geometric & Harmonic Sums

```math
sum(1 / 2^k, k, 0..infinity)
```

```math
sum(k * (k + 1), k, 1..m)
```
