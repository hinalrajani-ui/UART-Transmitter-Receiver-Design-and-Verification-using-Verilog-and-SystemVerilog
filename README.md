# UART Design and Verification

## Overview
An 8-bit UART transmitter and receiver connected in a loopback arrangement and verified using a SystemVerilog class-based testbench.

## Project files
- `uart_design.v` — UART RTL design.
- `uart_tb.sv` — SystemVerilog testbench.

## Design modules
- `baud_rate_generator` — Generates transmit and receive clock-enable pulses.
- `transmitter` — Transmits 8-bit data.
- `uart_receiver` — Receives serial data and provides `rdy` and `data_out`.
- `uart_top` — Integrates the baud-rate generator, transmitter, and receiver.

## Testbench
Includes an interface with clocking blocks, transaction and generator classes, driver, monitor, reference model, scoreboard, and functional coverage. The testbench is configured for 10 randomized transactions.
