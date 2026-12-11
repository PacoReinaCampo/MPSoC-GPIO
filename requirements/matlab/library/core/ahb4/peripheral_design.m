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

classdef peripheral_design < handle
    % Cycle-based GPIO model with the HDL reference register map.
    % Drive the sampled pad level with gpio_i. The returned gpio_o and gpio_oe
    % are the pad-driver value and enable. Each bus tick returns pre-edge outputs.

    properties (Constant)
        % Byte offsets from the bus base address.
        MODE = 0;
        DIRECTION = 4;
        OUTPUT = 8;
        INPUT = 12;
        TR_TYPE = 16;
        TR_LVL0 = 20;
        TR_LVL1 = 24;
        TR_STAT = 28;
        IRQ_ENA = 32;
    end

    properties (SetAccess = private)
        base_addr
        gpio_width
    end

    properties (Access = private)
        pin_mask
        mode = uint32(0)
        direction = uint32(0)
        out_latch = uint32(0)
        sync_first = uint32(0)
        sync_level = uint32(0)
        previous_level = uint32(0)
        trigger_edge = uint32(0)
        trigger_low = uint32(0)
        trigger_high = uint32(0)
        pending_events = uint32(0)
        irq_enable = uint32(0)
    end

    methods
        function reg = decode(obj, address)
            address = double(address);
            assert(isscalar(address) && isfinite(address) && address == floor(address) && ...
                address >= obj.base_addr && address < obj.base_addr + 36, ...
                'GPIO:Decode', 'Unmapped register address');
            reg = 4 * floor((address - obj.base_addr) / 4);
        end

        function value = read_word(obj, address, lanes)
            if nargin < 3
                lanes = 15;
            end
            value = bitand(obj.read_reg(obj.decode(address)), obj.byte_mask(lanes));
        end

        function write_word(obj, address, data, strobe)
            if nargin < 4
                strobe = 15;
            end
            reg = obj.decode(address);
            mask = obj.byte_mask(strobe);
            validateattributes(data, {'numeric'}, {'scalar', 'real', 'finite', 'integer', '>=', 0, '<=', 4294967295});
            if mask ~= 0
                obj.write_reg(reg, uint32(data), mask);
            end
        end
    end

    methods (Access = private)
        function configure_pins(obj, base_addr, gpio_width)
            validateattributes(base_addr, {'numeric'}, ...
                {'scalar', 'real', 'finite', 'integer', '>=', 0, '<=', 4294967260});
            assert(mod(double(base_addr), 4) == 0, 'GPIO:Config', 'Base address must be word aligned');
            validateattributes(gpio_width, {'numeric'}, {'scalar', 'real', 'finite', 'integer', '>=', 1, '<=', 32});
            obj.base_addr = double(base_addr);
            obj.gpio_width = double(gpio_width);
            obj.pin_mask = uint32(2^obj.gpio_width - 1);
        end

        function reset_core(obj)
            % Reset leaves every pin configured as an input and disables all triggers.
            obj.mode = uint32(0);
            obj.direction = uint32(0);
            obj.out_latch = uint32(0);
            obj.sync_first = uint32(0);
            obj.sync_level = uint32(0);
            obj.previous_level = uint32(0);
            obj.trigger_edge = uint32(0);
            obj.trigger_low = uint32(0);
            obj.trigger_high = uint32(0);
            obj.pending_events = uint32(0);
            obj.irq_enable = uint32(0);
        end

        function value = read_reg(obj, reg)
            switch reg
                case obj.MODE
                    value = obj.mode;
                case obj.DIRECTION
                    value = obj.direction;
                case obj.OUTPUT
                    value = obj.out_latch;
                case obj.INPUT
                    value = obj.sync_level;
                case obj.TR_TYPE
                    value = obj.trigger_edge;
                case obj.TR_LVL0
                    value = obj.trigger_low;
                case obj.TR_LVL1
                    value = obj.trigger_high;
                case obj.TR_STAT
                    value = obj.pending_events;
                otherwise
                    value = obj.irq_enable;
            end
        end

        function write_reg(obj, reg, data, mask)
            % Merge enabled bytes. TR_STAT clears only the bits written as ones.
            value = bitor(bitand(obj.read_reg(reg), bitcmp(mask)), bitand(data, mask));
            value = bitand(value, obj.pin_mask);
            switch reg
                case obj.MODE
                    obj.mode = value;
                case obj.DIRECTION
                    obj.direction = value;
                case obj.OUTPUT
                    obj.out_latch = value;
                case obj.TR_TYPE
                    obj.trigger_edge = value;
                case obj.TR_LVL0
                    obj.trigger_low = value;
                case obj.TR_LVL1
                    obj.trigger_high = value;
                case obj.TR_STAT
                    obj.pending_events = bitand(obj.pending_events, bitcmp(bitand(data, mask)));
                case obj.IRQ_ENA
                    obj.irq_enable = value;
                otherwise
                    error('GPIO:Access', 'INPUT is read-only');
            end
        end

        function out = pin_outputs(obj, out)
            % Open-drain pins release the driver when the output latch is high.
            out.gpio_o = bitand(obj.out_latch, bitcmp(obj.mode));
            out.gpio_oe = bitand(obj.direction, bitcmp(bitand(obj.mode, obj.out_latch)));
            out.irq_o = bitand(obj.pending_events, obj.irq_enable) ~= 0;
        end

        function hits = trigger_events(obj)
            % Level triggers test the synchronized value. Edge triggers also compare its history.
            low = bitand(bitcmp(obj.sync_level), bitor(bitcmp(obj.trigger_edge), obj.previous_level));
            high = bitand(obj.sync_level, bitor(bitcmp(obj.trigger_edge), bitcmp(obj.previous_level)));
            hits = bitor(bitand(obj.trigger_low, low), bitand(obj.trigger_high, high));
        end

        function advance(obj, gpio_i, hits)
            validateattributes(gpio_i, {'numeric', 'logical'}, ...
                {'scalar', 'real', 'finite', 'integer', '>=', 0, '<=', double(obj.pin_mask)});
            obj.previous_level = obj.sync_level;
            obj.sync_level = obj.sync_first;
            obj.sync_first = uint32(gpio_i);
            % Capture events even when IRQ is masked. Hardware set wins over software clear.
            obj.pending_events = bitor(obj.pending_events, hits);
        end
    end

    properties (Constant)
        HADDR_WIDTH = 32;
        HDATA_WIDTH = 32;
        IDLE = 0;
        BUSY = 1;
        NONSEQ = 2;
        SEQ = 3;
        OKAY = 0;
        ERROR = 1;
        SINGLE = 0;
        INCR = 1;
        WRAP4 = 2;
        INCR4 = 3;
        WRAP8 = 4;
        INCR8 = 5;
        WRAP16 = 6;
        INCR16 = 7;
    end

    properties (SetAccess = private)
        wait_states
    end

    properties (Access = private)
        pending = []
        error_phase = false
    end

    methods
        % Initialize the GPIO and the AHB4 interface state.
        function obj = peripheral_design(base_addr, gpio_width, wait_states)
            if nargin < 1
                base_addr = 0;
            end
            if nargin < 2
                gpio_width = 32;
            end
            if nargin < 3
                wait_states = 0;
            end
            obj.configure_pins(base_addr, gpio_width);
            obj.wait_states = obj.wait_count(wait_states);
        end

        % Advance the pipelined address and data phases, including wait states and the two-cycle ERROR response.
        function o = tick(obj, varargin)
            % Empty HREADY models a single slave tied to its own HREADYOUT.
            s = obj.inputs(struct('hsel', false, 'haddr', 0, 'htrans', 0, 'hwrite', false, 'hsize', 2, ...
                'hburst', 0, 'hprot', 0, 'hmastlock', false, 'hwdata', 0, 'hready', [], ...
                'hresetn', true, 'gpio_i', 0), varargin{:});
            if ~s.hresetn
                obj.pending = [];
                obj.error_phase = false;
                obj.reset_core();
            end
            o = struct('hreadyout', true, 'hresp', obj.OKAY, 'hrdata', uint32(0));
            o = obj.pin_outputs(o);
            hits = obj.trigger_events();
            if ~s.hresetn
                return;
            end
            global_ready = isempty(s.hready) || logical(s.hready);
            if ~isempty(obj.pending)
                p = obj.pending;
                if obj.error_phase
                    o.hresp = obj.ERROR;
                elseif p.wait > 0
                    o.hreadyout = false;
                    obj.pending.wait = p.wait-1;
                else
                    try
                        m = obj.lanes(p.addr, p.size);
                        obj.decode(p.addr);
                        if p.write
                            if global_ready
                                obj.write_word(p.addr, s.hwdata, m);
                            end
                        else
                            o.hrdata = obj.read_word(p.addr, m);
                        end
                    catch exc
                        if ~obj.is_bus_error(exc)
                            rethrow(exc);
                        end
                        % First ERROR cycle stalls; second ERROR cycle terminates.
                        o.hreadyout = false;
                        o.hresp = obj.ERROR;
                        obj.error_phase = true;
                    end
                end
            end
            if o.hreadyout && global_ready
                obj.pending = [];
                obj.error_phase = false;
                if s.hsel && any(s.htrans == [obj.NONSEQ obj.SEQ])
                    obj.pending = struct('addr', s.haddr, 'size', s.hsize, 'write', s.hwrite, 'wait', obj.wait_states);
                end
            end
            obj.advance(s.gpio_i, hits);
        end

        % Issue an address phase and drive the data phase until HREADYOUT completes the transfer.
        function o = transfer(obj, offset, data, size_code)
            if nargin < 3
                data = [];
            end
            if nargin < 4
                size_code = 2;
            end
            w = ~isempty(data);
            if ~w
                data = 0;
            end
            obj.tick('hsel', true, 'htrans', obj.NONSEQ, 'haddr', obj.base_addr+offset, 'hwrite', w, 'hsize', size_code);
            for k = 1:obj.wait_states+2
                o = obj.tick('hwdata', data);
                if o.hreadyout
                    return;
                end
            end
            error('GPIO:Timeout', 'AHB transfer did not complete');
        end

        % Write a GPIO register through the bus adapter.
        function write(obj, offset, data)
            o = obj.transfer(offset, data);
            assert(o.hresp == obj.OKAY, 'GPIO:Access', 'AHB write failed');
        end

        % Read a GPIO register through the bus adapter.
        function data = read(obj, offset)
            o = obj.transfer(offset);
            assert(o.hresp == obj.OKAY, 'GPIO:Access', 'AHB read failed');
            data = o.hrdata;
        end
    end

    methods (Static, Access = private)
        function s = inputs(s, varargin)
            if numel(varargin) == 1 && isstruct(varargin{1})
                t = varargin{1};
                assert(isscalar(t), 'GPIO:Input', 'Expected scalar structure');
                names = fieldnames(t);
                for k = 1:numel(names)
                    n = names{k};
                    assert(isfield(s, n), 'GPIO:Input', 'Unknown field: %s', n);
                    s.(n) = t.(n);
                end
            else
                assert(mod(numel(varargin), 2) == 0, 'GPIO:Input', 'Expected name/value pairs');
                for k = 1:2:numel(varargin)
                    n = char(varargin{k});
                    assert(isfield(s, n), 'GPIO:Input', 'Unknown field: %s', n);
                    s.(n) = varargin{k+1};
                end
            end
        end

        function s = lanes(address, size_code)
            a = double(address);
            n = double(size_code);
            assert(isscalar(a) && isfinite(a) && a >= 0 && a <= 4294967295 && a == floor(a) && ...
                isscalar(n) && any(n == [0 1 2]) && mod(a, 2^n) == 0, 'GPIO:Access', 'Unsupported size or alignment');
            s = uint32((2^(2^n)-1)*2^mod(a, 4));
        end

        function mask = byte_mask(strobe)
            validateattributes(strobe, {'numeric', 'logical'}, {'scalar', 'real', 'finite', 'integer', 'nonnegative', '<=', 15});
            mask = uint32(0);
            for k = 0:3
                if bitget(uint32(strobe), k+1)
                    mask = bitor(mask, bitshift(uint32(255), 8*k));
                end
            end
        end

        function yes = is_bus_error(exc)
            yes = strncmp(exc.identifier, 'GPIO:', 5) || strncmp(exc.identifier, 'MATLAB:expected', 15) || ...
                strncmp(exc.identifier, 'MATLAB:validators:', 18) || strncmp(exc.identifier, 'Octave:invalid-input-arg', 24);
        end

        function n = wait_count(n)
            validateattributes(n, {'numeric'}, {'scalar', 'real', 'finite', 'integer', 'nonnegative'});
            n = double(n);
        end
    end
end
