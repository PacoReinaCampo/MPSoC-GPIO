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
        PADDR_WIDTH = 32;
        PDATA_WIDTH = 32;
        PSTRB_WIDTH = 4;
        PPROT_WIDTH = 3;
    end

    properties (SetAccess = private)
        wait_states
    end

    properties (Access = private)
        pending = []
    end

    methods
        % Initialize the GPIO and the APB4 interface state.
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

        % Latch SETUP controls and complete the register access in ACCESS after any configured wait states.
        function out = tick(obj, varargin)
            s = obj.inputs(struct('psel', false, 'penable', false, 'paddr', 0, 'pwrite', false, ...
                'pwdata', 0, 'pstrb', 0, 'pprot', 0, 'presetn', true, 'gpio_i', 0), varargin{:});
            if ~s.presetn
                obj.pending = [];
                obj.reset_core();
            end
            out = struct('pready', false, 'prdata', uint32(0), 'pslverr', false);
            out = obj.pin_outputs(out);
            hits = obj.trigger_events();
            if ~s.presetn
                return;
            end
            request = [double(s.paddr) double(s.pwrite) double(s.pwdata) double(s.pstrb) double(s.pprot)];
            if ~s.psel
                obj.pending = [];
            elseif ~s.penable
                % Capture setup phase; complete only in an access phase.
                obj.pending = struct('request', request, 'wait', obj.wait_states);
            elseif ~isempty(obj.pending)
                if obj.pending.wait > 0
                    obj.pending.wait = obj.pending.wait-1;
                else
                    out.pready = true;
                    try
                        assert(isequal(request, obj.pending.request), 'GPIO:Access', 'APB controls changed');
                        obj.lanes(s.paddr, 2);
                        if s.pwrite
                            obj.write_word(s.paddr, s.pwdata, s.pstrb);
                        else
                            assert(s.pstrb == 0, 'GPIO:Access', 'PSTRB must be zero for reads');
                            out.prdata = obj.read_word(s.paddr);
                        end
                    catch exc
                        if ~obj.is_bus_error(exc)
                            rethrow(exc);
                        end
                        out.pslverr = true;
                    end
                    obj.pending = [];
                end
            else
                out.pready = true;
                out.pslverr = true;
            end
            obj.advance(s.gpio_i, hits);
        end

        % Drive SETUP, then hold the ACCESS controls until PREADY is asserted.
        function out = transfer(obj, offset, data, strobe)
            if nargin < 3
                data = [];
            end
            if nargin < 4
                strobe = 15*~isempty(data);
            end
            w = ~isempty(data);
            if ~w
                data = 0;
            end
            s = struct('psel', true, 'penable', false, 'paddr', obj.base_addr+offset, ...
                'pwrite', w, 'pwdata', data, 'pstrb', strobe);
            obj.tick(s);
            s.penable = true;
            for k = 1:obj.wait_states+1
                out = obj.tick(s);
                if out.pready
                    return;
                end
            end
            error('GPIO:Timeout', 'APB transfer did not complete');
        end

        % Write a GPIO register through the bus adapter.
        function write(obj, offset, data)
            o = obj.transfer(offset, data);
            assert(~o.pslverr, 'GPIO:Access', 'APB write failed');
        end

        % Read a GPIO register through the bus adapter.
        function data = read(obj, offset)
            o = obj.transfer(offset);
            assert(~o.pslverr, 'GPIO:Access', 'APB read failed');
            data = o.prdata;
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
