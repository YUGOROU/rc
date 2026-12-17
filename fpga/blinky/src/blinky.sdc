// Tang Nano 4K: 27 MHz oscillator on pin 45 (period 37.037 ns)
create_clock -name clk -period 37.037 -waveform {0 18.518} [get_ports {clk}]
