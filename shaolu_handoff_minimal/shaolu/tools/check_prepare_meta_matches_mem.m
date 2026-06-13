function check_prepare_meta_matches_mem()
script_dir = fileparts(mfilename('fullpath'));
repo_root = fileparts(script_dir);
mem_dir = fullfile(repo_root, 'fixed', 'shinFPGA', 'mem');
S = load(fullfile(mem_dir, 'prepare_meta.mat'));

w1_mem = read_signed_mem(fullfile(mem_dir, 'w1.mem'), 12);
w2_mem = read_signed_mem(fullfile(mem_dir, 'w2.mem'), 12);
b1_mem = read_signed_mem(fullfile(mem_dir, 'b1.mem'), 12);
b2_mem = read_signed_mem(fullfile(mem_dir, 'b2.mem'), 12);
x_mem = read_signed_mem(fullfile(mem_dir, 'x_valid.mem'), 12);

w1_vec = reshape(S.w1_q.', [], 1);
w2_vec = reshape(S.w2_q.', [], 1);

fprintf('w1_diff=%d\n', nnz(double(w1_mem) ~= double(w1_vec)));
fprintf('w2_diff=%d\n', nnz(double(w2_mem) ~= double(w2_vec)));
fprintf('b1_diff=%d\n', nnz(double(b1_mem) ~= double(S.b1_q(:))));
fprintf('b2_diff=%d\n', nnz(double(b2_mem) ~= double(S.b2_q(:))));
fprintf('x_diff=%d\n', nnz(double(x_mem) ~= double(S.x_q(:))));
end

function data = read_signed_mem(path, bit_width)
fid = fopen(path, 'r');
if fid < 0
    error('Failed to open %s', path);
end
cleanup = onCleanup(@() fclose(fid));
vals = [];
while true
    line = fgetl(fid);
    if ~ischar(line)
        break;
    end
    line = strtrim(line);
    if isempty(line)
        continue;
    end
    u = bin2dec(line);
    if u >= 2^(bit_width - 1)
        u = u - 2^bit_width;
    end
    vals(end + 1, 1) = u; %#ok<AGROW>
end
data = int32(vals);
end
