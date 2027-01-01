---
title: Primes, Divisibility & Modular Arithmetic
description: Interactive prime factorization and primality testing, live GCD-LCM conservation, Fermat's Little Theorem modulo primes, and prime-density asymptotics.
---

# Primes, Divisibility & Modular Arithmetic

Elementary number theory studies the multiplicative structure of the integers — how every whole number decomposes uniquely into primes, how Euclidean remainders reveal greatest common divisors, and how arithmetic wraps cyclically modulo a prime $p$.

## Fundamental Theorem of Arithmetic

Every integer $n > 1$ factors uniquely into prime powers. Enter any integer $n$ below to inspect its prime factorization and primality (try a highly composite number like `2520`, a Mersenne prime like `8191`, or a Carmichael number like `561`):

```math
n := input(2520, label: 'Integer n')
```

```math
factor(n)
```

```math
isPrime(n)
```

## Greatest Common Divisor & Least Common Multiple

Any two positive integers $a$ and $b$ satisfy the exact multiplicative conservation identity:

$$
gcd(a, b) * lcm(a, b) = a * b
$$

Enter any pair of positive integers below to verify their GCD, LCM, and product identity live:

```math
a := input(840, label: 'Integer a');
b := input(1260, label: 'Integer b')
```

```math
g := gcd(a, b);
l := lcm(a, b);
g * l - a * b
```

For $a$ = {{a}} and $b$ = {{b}}, $gcd(a, b)$ = {{g}} and $lcm(a, b)$ = {{l}}. Multi-argument forms extend cleanly to sets of integers:

```math
gcd(840, 1260, 1512)
```

```math
lcm(18, 24, 30)
```

## Modular Arithmetic & Fermat's Little Theorem

In arithmetic modulo a prime $p$, Fermat's Little Theorem guarantees that every integer $c$ not divisible by $p$ returns to $1$ after $p - 1$ multiplications — that is, `c^(p - 1) ≡ 1 (mod p)`. Choose a base `c < p` and prime modulus $p$ below to verify Fermat's theorem live across every pair, alongside a larger modular power:

```math
c := slider(2..10, default: 3, step: 1, label: 'Base c');
p := select([11, 13, 17, 19], style: 'segmented', default: 1, label: 'Prime modulus p')
```

```math
fermat := mod(c^(p - 1), p)
```

```math
mod(2^10, 97)
```

## Prime Density & the Prime Number Theorem

Although primes appear unpredictably at small scales, the **Prime Number Theorem** proves that the asymptotic count of primes below $x$ grows like $x / \ln(x)$, meaning the local density of primes near $x$ decays gently as $1 / \ln(x)$:

```math
plot(1 / ln(x), x, x: 2..500, yLabel: 'Density', title: 'Asymptotic Prime Density 1 / ln(x)', height: 360)
```

```math
plot(x / ln(x), x, x: 2..1000, yLabel: 'Count', title: 'Prime-Counting Approximation π(x) ≈ x / ln(x)', height: 360)
```
