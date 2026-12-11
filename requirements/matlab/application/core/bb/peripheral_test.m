%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% Copyright (c) 2020-2024 by the author(s)                                      ##
%%                                                                               ##
%% Permission is hereby granted, free of charge, to any person obtaining a copy  ##
%% of this software and associated documentation files (the "Software"), to deal ##
%% in the Software without restriction, including without limitation the rights  ##
%% to use, copy, modify, merge, publish, distribute, sublicense, and/or sell     ##
%% copies of the Software, and to permit persons to whom the Software is         ##
%% furnished to do so, subject to the following conditions:                      ##
%%                                                                               ##
%% The above copyright notice and this permission notice shall be included in    ##
%% all copies or substantial portions of the Software.                           ##
%%                                                                               ##
%% THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR    ##
%% IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,      ##
%% FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE   ##
%% AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER        ##
%% LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, ##
%% OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN     ##
%% THE SOFTWARE.                                                                 ##
%%                                                                               ##
%% ============================================================================= ##
%% Author(s):                                                                    ##
%%   Paco Reina Campo <pacoreinacampo@queenfield.tech>                           ##
%%                                                                               ##
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

% Load the model paired with this bus test regardless of the working directory.
test_dir = fileparts(mfilename('fullpath'));
addpath(fullfile(test_dir, '..', '..', '..', 'library', 'core', 'bb'));
gpio = peripheral_design(384, 19);

out = gpio.tick();
assert(out.gpio_o == 0 && out.gpio_oe == 0 && ~out.irq_o);

% Program the pad drivers through the bus. Pins 1 and 17 are open-drain.
gpio.write(gpio.MODE, hex2dec('20002'));
gpio.write(gpio.DIRECTION, hex2dec('70007'));
gpio.write(gpio.OUTPUT, hex2dec('FFFFFFFF'));
assert(gpio.read(gpio.OUTPUT) == hex2dec('7FFFF'));
out = gpio.tick();
assert(out.gpio_o == hex2dec('5FFFD') && out.gpio_oe == hex2dec('50005'));
gpio.write(gpio.OUTPUT, hex2dec('20000'));
out = gpio.tick();
assert(out.gpio_o == 0 && out.gpio_oe == hex2dec('50007'));

% Two sample stages separate the pad level from INPUT.
read = @(reg) gpio.read_word(gpio.base_addr + reg);
write = @(reg, value) gpio.write_word(gpio.base_addr + reg, value);
pad = hex2dec('71234');
gpio.tick('gpio_i', pad);
assert(read(gpio.INPUT) == 0);
gpio.tick('gpio_i', pad);
assert(read(gpio.INPUT) == pad && read(gpio.OUTPUT) == hex2dec('20000'));
for k = 1:3
    gpio.tick();
end

% Capture edges even when the interrupt output is masked.
gpio.write(gpio.TR_TYPE, 3);
gpio.write(gpio.TR_LVL0, 1);
gpio.write(gpio.TR_LVL1, 3);
for k = 1:4
    out = gpio.tick('gpio_i', 3);
    assert(~out.irq_o);
end
assert(read(gpio.TR_STAT) == 3);
write(gpio.IRQ_ENA, 1);
out = gpio.tick('gpio_i', 3);
assert(out.irq_o);
write(gpio.TR_STAT, 1);
out = gpio.tick('gpio_i', 3);
assert(~out.irq_o && read(gpio.TR_STAT) == 2);
for k = 1:3
    out = gpio.tick('gpio_i', 2);
    assert(~out.irq_o);
end
out = gpio.tick('gpio_i', 2);
assert(out.irq_o);
write(gpio.TR_STAT, 3);
assert(read(gpio.TR_STAT) == 0);

% Active levels re-latch after a write-one-to-clear until the levels change.
write(gpio.TR_LVL0, hex2dec('20001'));
write(gpio.TR_LVL1, hex2dec('40003'));
write(gpio.IRQ_ENA, hex2dec('60000'));
for k = 1:4
    gpio.tick('gpio_i', hex2dec('40002'));
end
assert(read(gpio.TR_STAT) == hex2dec('60000'));
write(gpio.TR_STAT, hex2dec('60000'));
gpio.tick('gpio_i', hex2dec('40002'));
assert(read(gpio.TR_STAT) == hex2dec('60000'));
for k = 1:4
    gpio.tick('gpio_i', hex2dec('20002'));
end
write(gpio.TR_STAT, hex2dec('20000'));
assert(read(gpio.TR_STAT) == hex2dec('40000'));
write(gpio.TR_STAT, hex2dec('40000'));
out = gpio.tick('gpio_i', hex2dec('20002'));
assert(~out.irq_o);

gpio.tick('puc_rst', true);
assert(gpio.read(gpio.DIRECTION) == 0 && gpio.read(gpio.TR_STAT) == 0);
fprintf('BackBone GPIO tests passed.\n');
