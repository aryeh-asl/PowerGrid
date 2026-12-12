function b = mdl_block(type, name, pos, ports, varargin)
%MDL_BLOCK  Block description for MDL_WRITE.
b = struct('type', type, 'name', name, 'pos', pos, 'ports', ports, 'params', {varargin});
end
