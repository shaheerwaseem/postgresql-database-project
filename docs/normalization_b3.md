
# B3 — 3NF but Not BCNF

## 1. Original Relation

usher_assignment(
    performance_code,
    section_code,
    usher_id
)

The official scenario provides two conditions:

- For a given performance and section,
  there is exactly one usher.
- Each usher always works in the same section.

## 2. Functional Dependencies

FD1:
(performance_code, section_code) -> usher_id

FD2:
usher_id -> section_code

For simplicity, the following abbreviations
are used:

P = performance_code
S = section_code
U = usher_id

Therefore:

PS -> U
U -> S

## 3. Candidate Keys

### Candidate Key 1

(performance_code, section_code)

Attribute closure:

(PS)+ = {P, S, U}

Using FD1, performance_code and section_code
determine usher_id.

Therefore, PS is a candidate key.

### Candidate Key 2

(performance_code, usher_id)

Attribute closure:

(PU)+ = {P, U, S}

Using FD2, usher_id determines section_code.

Therefore, PU is also a candidate key.

Neither key contains unnecessary attributes.

The two candidate keys are:

- (performance_code, section_code)
- (performance_code, usher_id)

All three attributes are prime attributes
because each belongs to at least one
candidate key.

## 4. Third Normal Form (3NF)

A relation satisfies 3NF if, for every
non-trivial functional dependency X -> A:

- X is a superkey, or
- A is a prime attribute.

### Checking FD1

(performance_code, section_code) -> usher_id

The determinant is a candidate key.

Therefore, FD1 satisfies 3NF.

### Checking FD2

usher_id -> section_code

usher_id is not a superkey because it
does not determine performance_code.

However, section_code is a prime attribute.

Therefore, FD2 also satisfies 3NF.

Conclusion:

The original relation is in 3NF.

## 5. Boyce-Codd Normal Form (BCNF)

A relation satisfies BCNF if, for every
non-trivial functional dependency X -> Y,
X is a superkey.

FD1 satisfies BCNF because its determinant
is a candidate key.

However, FD2 violates BCNF:

usher_id -> section_code

usher_id is not a superkey.

Its closure is:

U+ = {U, S}

It cannot determine performance_code.

Conclusion:

The original relation is in 3NF
but not in BCNF.

## 6. BCNF Decomposition

To remove the BCNF violation, decompose
the original relation into two relations.

### UsherSection

usher_section(
    usher_id,
    section_code
)

Primary key:
usher_id

Functional dependency:

usher_id -> section_code

The determinant is a candidate key.

Therefore, this relation satisfies BCNF.

### PerformanceUsher

performance_usher(
    performance_code,
    usher_id
)

Primary key:
(performance_code, usher_id)

usher_id is also a foreign key referencing
usher_section.

There are no non-trivial functional
dependencies with non-superkey determinants.

Therefore, this relation satisfies BCNF.

## 7. Lossless Join

The two decomposed relations share usher_id.

usher_id is the primary key of usher_section.

Therefore, the common attribute determines
all attributes of one decomposed relation.

This proves that the decomposition is lossless.

The original relation can be reconstructed
using:

SELECT
    p.performance_code,
    s.section_code,
    p.usher_id
FROM performance_usher p
JOIN usher_section s
    ON p.usher_id = s.usher_id;

## 8. Dependency Preservation

FD2 is preserved directly in usher_section:

usher_id -> section_code

However, FD1 is not preserved directly:

(performance_code, section_code) -> usher_id

The attributes required to enforce FD1
are distributed across both relations.

For example:

### usher_section

| usher_id | section_code |
|---|---|
| U01 | SEC1 |
| U02 | SEC1 |

### performance_usher

| performance_code | usher_id |
|---|---|
| P01 | U01 |
| P01 | U02 |

Both tables satisfy their individual
primary key constraints.

However, joining them produces:

| performance_code | section_code | usher_id |
|---|---|---|
| P01 | SEC1 | U01 |
| P01 | SEC1 | U02 |

This violates FD1 because two ushers
are assigned to the same performance
and section.

Therefore, the BCNF decomposition is
lossless but not dependency preserving.

An additional cross-table constraint
or trigger would be needed to enforce FD1.

## 9. Comparison

| Property | Original Relation | Decomposed Relations |
|---|---|---|
| 3NF | Yes | Yes |
| BCNF | No | Yes |
| Dependency preservation | Yes | No |
| Lossless decomposition | Not applicable | Yes |

## 10. Relationship to the Actual Database

This normalization exercise uses the
specific functional dependencies supplied
in the B3 scenario.

The actual Ladin Tickets database uses
the following usher assignment structure:

usher_assignment(
    staff_id,
    performance_id,
    section_id
)

Primary key:
(staff_id, performance_id)

This design allows staff members to work
in different sections during different
performances.

The fixed-section dependency used in
the B3 exercise is not imposed on the
actual database.

## 11. Conclusion

The original usher_assignment relation
has two candidate keys.

It satisfies 3NF because every attribute
is prime.

It violates BCNF because usher_id determines
section_code without being a superkey.

The BCNF decomposition removes this
violation and is lossless.

However, it does not preserve every
original functional dependency.
