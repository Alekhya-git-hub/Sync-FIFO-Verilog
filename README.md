# Sync-FIFO-Verilog
A synchronous FIFO in Verilog, 16 bits wide and 32 entries deep, with a testbench that checks itself against a reference model. The width and depth are parameters, so they can be changed.

It has four flags: full, empty, almost full and almost empty.

## What's in this repo

- `design.sv`: the FIFO
- `testbench.sv`: the testbench
- `sim_log.txt`: output of the final run
- `images/`: waveform screenshots

## How it works

The FIFO keeps a write pointer, a read pointer and a counter of how many entries are stored. The flags come from the counter. If you write while it is full, or read while it is empty, nothing happens. If you read and write in the same cycle, the count stays the same.

## Testing

The testbench has a small model of the FIFO inside it. Every clock cycle it works out what the data and the flags should be and compares them with the design. If they differ, it prints an error with the time.

The tests are: reset, filling to full, writing while full, emptying, reading while empty, reading and writing at the same time (also when full and when empty), many transfers so the pointers wrap around, 3000 cycles of random inputs, and a reset in the middle of running.

Final result:

```
Writes accepted: 1747, Reads accepted: 1679
RESULT: PASS (0 errors)
```

I ran it with Icarus Verilog on EDA Playground. To run it yourself, paste the two files into EDA Playground and pick Icarus Verilog, or use:

```
iverilog -g2012 -o sim design.sv testbench.sv
vvp sim
```

## Waveforms

Whole run: directed tests first, then the random test.

![Full run](images/01_full_regression_overview.png)

Filling up. The count reaches 32 and full goes high. Extra writes are ignored.

![Fill to full](images/02_fill_to_full.png)

Emptying. The count goes down to 0 and empty goes high.

![Drain to empty](images/03_drain_to_empty.png)

Reading and writing together. The count stays the same.

![Read and write together](images/04_simultaneous_read_write.png)



Konatham Alekhya, B.Tech ECE, Guru Nanak Institute of Technology
