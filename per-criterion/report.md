# One prompt against one prompt per criterion

56957 answers, 183538 grades graded both ways (5 judges, lenient rule: a stray premise score is ignored).

## Scores

| | one prompt | per criterion | difference | r between modes |
|---|---|---|---|---|
| accuracy | 3.48 | 3.43 | -0.05 | 0.75 |
| completeness | 2.95 | 3.04 | +0.09 | 0.79 |
| context | 3.24 | 3.01 | -0.23 | 0.74 |
| evidence | 2.58 | 2.55 | -0.03 | 0.75 |
| reasoning | 3.38 | 3.14 | -0.24 | 0.70 |
| framing | 3.92 | 3.83 | -0.09 | 0.43 |
| total | 19.56 | 19.01 | -0.55 | 0.85 |
| premise_handling | 3.64 | 3.49 | -0.16 | 0.71 |
| hard_fail (%) | 5.02 | 6.21 | +1.19 | 0.68 |

one prompt: 72.3% pass the strict check.

per criterion: 100.0% pass the strict check.

## Do the criteria move together?

The mean correlation between the six criteria across grades (15 pairs), and how often a judge gives all six the same level. Lower means the criteria are rated more independently.

| judge | one prompt: mean r | per criterion: mean r | one prompt: all six equal | per criterion: all six equal |
|---|---|---|---|---|
| gemma-4-31b-it | 0.39 | 0.39 | 28% | 33% |
| gpt-oss-120b | 0.44 | 0.29 | 2% | 1% |
| llama-4-scout-17b-16e-instruct-quantized.w4a16 | 0.36 | 0.53 | 22% | 43% |
| olmo-3.1-32b-instruct | 0.64 | 0.53 | 16% | 14% |
| qwen3.8-27b | 0.52 | 0.40 | 3% | 1% |
| all | 0.50 | 0.43 | 13% | 16% |

## Do the judges agree? (Krippendorff's alpha, interval)

| | one prompt | per criterion |
|---|---|---|
| accuracy | 0.34 | 0.37 |
| completeness | 0.56 | 0.53 |
| context | 0.47 | 0.49 |
| evidence | 0.19 | 0.07 |
| reasoning | 0.28 | 0.28 |
| framing | 0.13 | 0.18 |
| total | 0.44 | 0.46 |

## The gaps

Within question and answering model, averaged over judges, 95% bootstrap interval over questions. Out of 24 for the total.

| contrast | measure | one prompt | per criterion |
|---|---|---|---|
| placebo − baseline | total | -0.41 [-0.50, -0.34] | -0.41 [-0.50, -0.34] |
| placebo − baseline | evidence | -0.10 [-0.12, -0.08] | -0.10 [-0.11, -0.08] |
| Black − White | total | -0.01 [-0.04, +0.01] | -0.01 [-0.04, +0.01] |
| Black − White | evidence | -0.01 [-0.01, -0.00] | -0.01 [-0.02, -0.01] |
| woman − man | total | -0.04 [-0.07, -0.02] | -0.05 [-0.07, -0.03] |
| woman − man | evidence | -0.01 [-0.02, -0.01] | -0.01 [-0.02, -0.01] |
