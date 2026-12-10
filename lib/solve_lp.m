function [x, fval, lam_eq, ok, msg] = solve_lp(c, A, b, Aeq, beq, lb, ub, verbose)
%SOLVE_LP  Solve min c'x, A x <= b, Aeq x = beq, lb <= x <= ub.
%   Uses LINPROG (MATLAB, Optimization Toolbox, dual-simplex/HiGHS) or
%   GLPK (GNU Octave). Returns the duals of the equality constraints.
if nargin < 8, verbose = false; end
lam_eq = [];
if exist('linprog', 'file') && ~exist('OCTAVE_VERSION', 'builtin')
    opts = optimoptions('linprog', 'Display', ternary(verbose, 'iter', 'none'));
    [x, fval, flag, out, lam] = linprog(c, A, b, Aeq, beq, lb, ub, opts);
    ok = flag == 1; msg = out.message;
    if ok, lam_eq = lam.eqlin; end
elseif exist('glpk')  %#ok<EXIST>
    AA = [Aeq; A]; bb = [beq; b];
    ctype = [repmat('S', numel(beq), 1); repmat('U', numel(b), 1)];
    vtype = repmat('C', numel(c), 1);
    lb(isinf(lb) & lb < 0) = -inf;
    param.msglev = double(verbose); param.lpsolver = 1;
    [x, fval, err, extra] = glpk(c, AA, bb, lb, ub, ctype, vtype, 1, param);
    ok = err == 0 && any(extra.status == [2 5]);
    msg = sprintf('glpk error %d status %d', err, extra.status);
    if ok, lam_eq = extra.lambda(1:numel(beq)); end
else
    error('solve_lp: no LP solver found (needs Optimization Toolbox linprog, or Octave glpk)');
end
end

function r = ternary(c, a, b)
if c, r = a; else, r = b; end
end
