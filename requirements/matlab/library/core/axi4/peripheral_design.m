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
        AXI_ADDR_WIDTH = 32;
        AXI_DATA_WIDTH = 32;
        AXI_STRB_WIDTH = 4;
        OKAY = 0;
        EXOKAY = 1;
        SLVERR = 2;
        DECERR = 3;
        FIXED = 0;
        INCR = 1;
        WRAP = 2;
    end

    properties (SetAccess = private)
        id_width
    end

    properties (Access = private)
        aw = [];
        ar = [];
        w = [];
        b = [];
        r = [];
    end

    methods
        % Initialize the GPIO and the AXI4 interface state.
        function obj = peripheral_design(base_addr, gpio_width, id_width)
            if nargin < 1
                base_addr = 0;
            end
            if nargin < 2
                gpio_width = 32;
            end
            if nargin < 3
                id_width = 4;
            end
            obj.configure_pins(base_addr, gpio_width);
            validateattributes(id_width, {'numeric'}, {'scalar', 'integer', '>=', 1, '<=', 16});
            obj.id_width = id_width;
        end

        % Buffer independent address and data handshakes and hold B and R responses under backpressure.
        function o = tick(obj, varargin)
            s = obj.inputs(struct('awvalid', false, 'awaddr', 0, 'awlen', 0, 'awsize', 2, ...
                'awburst', 1, 'awid', 0, 'awlock', 0, 'awcache', 0, 'awprot', 0, 'awqos', 0, 'awregion', 0, ...
                'wvalid', false, 'wdata', 0, 'wstrb', 15, 'wlast', true, 'bready', false, ...
                'arvalid', false, 'araddr', 0, 'arlen', 0, 'arsize', 2, 'arburst', 1, 'arid', 0, 'arlock', 0, ...
                'arcache', 0, 'arprot', 0, 'arqos', 0, 'arregion', 0, 'rready', false, 'aresetn', true, 'gpio_i', 0), varargin{:});
            if ~s.aresetn
                obj.clear_channels();
                obj.reset_core();
            end
            o = struct('awready', s.aresetn && isempty(obj.aw) && isempty(obj.b), ...
                'wready', s.aresetn && isempty(obj.w) && isempty(obj.b), ...
                'arready', s.aresetn && isempty(obj.ar) && isempty(obj.r), ...
                'bvalid', ~isempty(obj.b), 'bid', 0, 'bresp', obj.OKAY, 'rvalid', ~isempty(obj.r), ...
                'rid', 0, 'rdata', uint32(0), 'rresp', obj.OKAY, 'rlast', false);
            o = obj.pin_outputs(o);
            hits = obj.trigger_events();
            if o.bvalid
                o.bid = obj.b.ident;
                o.bresp = obj.b.resp;
            end
            if o.rvalid
                o.rid = obj.r.ident;
                o.rdata = obj.r.data;
                o.rresp = obj.r.resp;
                o.rlast = obj.r.last;
            end
            if ~s.aresetn
                return;
            end
            if o.bvalid && s.bready
                obj.b = [];
            end
            if o.rvalid && s.rready
                if obj.r.last
                    obj.ar = [];
                end
                obj.r = [];
            end
            if s.awvalid && o.awready
                obj.aw = obj.burst(s.awaddr, s.awlen, s.awsize, s.awburst, s.awid, s.awlock);
            end
            if s.arvalid && o.arready
                obj.ar = obj.burst(s.araddr, s.arlen, s.arsize, s.arburst, s.arid, s.arlock);
            end
            if s.wvalid && o.wready
                obj.w = struct('data', s.wdata, 'strobe', s.wstrb, 'last', logical(s.wlast));
            end
            % Buffer W independently so write data may precede its address.
            if ~isempty(obj.aw) && ~isempty(obj.w)
                t = obj.aw;
                w = obj.w;
                expected = t.index == t.count;
                if w.last ~= expected
                    t.resp = max(t.resp, obj.SLVERR);
                elseif ~isempty(t.addresses)
                    a = t.addresses(t.index);
                    try
                        obj.byte_mask(w.strobe);
                        assert(bitand(uint32(w.strobe), bitcmp(obj.lanes(a, t.size))) == 0, ...
                            'GPIO:Access', 'Strobe outside transfer lanes');
                        obj.write_word(a, w.data, w.strobe);
                    catch exc
                        if ~obj.is_bus_error(exc)
                            rethrow(exc);
                        end
                        t.resp = max(t.resp, obj.error_response(exc));
                    end
                end
                obj.w = [];
                t.index = t.index+1;
                obj.aw = t;
                if expected || w.last
                    obj.b = struct('ident', t.ident, 'resp', t.resp);
                    obj.aw = [];
                end
            elseif ~isempty(obj.ar) && isempty(obj.r)
                t = obj.ar;
                d = uint32(0);
                resp = t.resp;
                if ~isempty(t.addresses)
                    a = t.addresses(t.index);
                    try
                        d = obj.read_word(a, obj.lanes(a, t.size));
                    catch exc
                        if ~obj.is_bus_error(exc)
                            rethrow(exc);
                        end
                        resp = obj.error_response(exc);
                    end
                end
                obj.r = struct('ident', t.ident, 'data', d, 'resp', resp, 'last', t.index == t.count);
                t.index = t.index+1;
                obj.ar = t;
            end
            obj.advance(s.gpio_i, hits);
        end

        % Send one AW/W request pair and collect the B response.
        function o = write_transfer(obj, offset, data, strobe, size_code)
            if nargin < 4
                strobe = 15;
            end
            if nargin < 5
                size_code = 2;
            end
            o = obj.tick('awvalid', true, 'awaddr', obj.base_addr+offset, 'awsize', size_code, ...
                'wvalid', true, 'wdata', data, 'wstrb', strobe);
            assert(o.awready && o.wready, 'GPIO:Busy', 'AXI write request not accepted');
            o = obj.tick('bready', true);
            assert(o.bvalid, 'GPIO:Timeout', 'Missing AXI write response');
        end

        % Send one AR request and collect the R response.
        function o = read_transfer(obj, offset, size_code)
            if nargin < 3
                size_code = 2;
            end
            o = obj.tick('arvalid', true, 'araddr', obj.base_addr+offset, 'arsize', size_code);
            assert(o.arready, 'GPIO:Busy', 'AXI read request not accepted');
            o = obj.tick('rready', true);
            assert(o.rvalid && o.rlast, 'GPIO:Timeout', 'Missing AXI read response');
        end

        % Write a GPIO register through the bus adapter.
        function write(obj, offset, data)
            o = obj.write_transfer(offset, data);
            assert(o.bresp == obj.OKAY, 'GPIO:Access', 'AXI write failed');
        end

        % Read a GPIO register through the bus adapter.
        function data = read(obj, offset)
            o = obj.read_transfer(offset);
            assert(o.rresp == obj.OKAY, 'GPIO:Access', 'AXI read failed');
            data = o.rdata;
        end
    end

    methods (Access = private)
        % Discard outstanding AXI4 channel state on reset.
        function clear_channels(obj)
            obj.aw = [];
            obj.ar = [];
            obj.w = [];
            obj.b = [];
            obj.r = [];
        end

        % Validate the burst and compute beat addresses without crossing a 4 KiB boundary.
        function t = burst(obj, address, len, size_code, kind, ident, lock)
            a = double(address);
            n = double(len)+1;
            z = double(size_code);
            count_valid = isscalar(n) && isfinite(n) && n == floor(n) && n >= 1 && n <= 256;
            valid = count_valid && any(z == [0 1 2]) && a >= 0 && a <= 4294967295 && a == floor(a) && ...
                mod(a, 2^z) == 0 && any(kind == [obj.FIXED obj.INCR obj.WRAP]) && ~lock && ...
                (kind ~= obj.FIXED || n <= 16) && (kind ~= obj.WRAP || any(n == [2 4 8 16])) && ...
                ident >= 0 && ident<2^obj.id_width && ident == floor(ident);
            addresses = [];
            if valid
                step = 2^z;
                boundary = floor(a/(n*step))*(n*step);
                if kind == obj.FIXED
                    addresses = repmat(a, 1, n);
                else
                    addresses = a+(0:n-1)*step;
                end
                if kind == obj.WRAP
                    addresses = boundary+mod(addresses-boundary, n*step);
                end
                valid = all(floor(addresses/4096) == floor(a/4096)) && ...
                    all(floor((addresses+step-1)/4096) == floor(a/4096)) && all(addresses+step-1 <= 4294967295);
            end
            resp = obj.OKAY;
            if ~valid
                addresses = [];
                resp = obj.SLVERR;
            end
            t = struct('addresses', addresses, 'count', max(1, min(n, 256)), 'index', 1, 'size', z, 'ident', ident, 'resp', resp);
        end

        % Translate an address decode or register access failure to an AXI4 response.
        function r = error_response(obj, exc)
            r = obj.SLVERR;
            if strcmp(exc.identifier, 'GPIO:Decode')
                r = obj.DECERR;
            end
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
