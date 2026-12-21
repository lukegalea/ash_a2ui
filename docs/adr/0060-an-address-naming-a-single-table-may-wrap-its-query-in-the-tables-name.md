# 0060. An address naming a single table may wrap its query in the table's name

- Status: proposed
- Date: 2026-12-18

## Context

A host rendering several surfaces writes every table's state in the multi-table
address shape, `?q[<table>][<param>]=<value>`. A surface with one table read the
URL's `q` as the table's own state (`?q[preset]=archived`), so the named shape was
silently ignored: a single table's address lost its deep link.

## Decision

1. On a surface with exactly one table, a `q` of exactly one key holding a map —
   the key the single table's own name, and not one of the reserved query keys
   (`preset filters ranges search sort page pageSize`) — is read as the inner map.
2. Everything else is unchanged: the flat form still works on a single table, and
   on a multi-table surface the flat `q` stays dropped (ambiguous) and
   `q[<table>]` stays per table.
3. The write-back keeps the flat form with `replace: true`, so an aliased address
   heals on the first state change.

## Consequences

- Hosts may address single- and multi-table surfaces with one shape.
- A single table named `preset`, `search`, and so on cannot be aliased under its
  own name — the reserved keys win; the flat form still works.

## Reversal

Drop the alias; single-table surfaces read the flat `q` only.
