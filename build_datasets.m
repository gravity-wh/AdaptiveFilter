function data = build_datasets(y, u, cfg)
%BUILD_DATASETS  Construct sliding-window datasets for adaptive filtering.
%
%   DATA = BUILD_DATASETS(Y, U, CFG) builds the regressor matrix X and
%   reference vector D using the dataset configuration structure.  The
%   function enforces the row-vector convention, handles estimation vs
%   equalization delay alignment via DELAY_MANAGER, and partitions the
%   samples into training/validation splits for subsequent algorithms.
%
%   Required cfg fields:
%       windowLength : number of taps in each regressor column (L)
%       delay        : reference delay D (>=0)
%       trainRatio   : fraction of samples reserved for training (0,1)
%       mode         : 'estimation' or 'equalization'
%
%   Outputs:
%       data.all.X / data.all.D : complete datasets
%       data.train / data.val   : structures with X and D subsets
%       data.indices            : bookkeeping for sample/reference indices
%       data.meta               : metadata for experiment logging
%
%   See also DELAY_MANAGER, GEN_TX_SIGNAL, APPLY_CHANNEL, ADD_CSCG_NOISE.

arguments
    y (1,:) double
    u (1,:) double
    cfg struct
end

L = cfg.windowLength;
D = cfg.delay;
trainRatio = cfg.trainRatio;
mode = lower(string(cfg.mode));
if L <= 0
    error('build_datasets:BadWindow', 'windowLength must be positive.');
end
if D < 0
    error('build_datasets:NegativeDelay', 'delay must be non-negative.');
end
if trainRatio <= 0 || trainRatio >= 1
    error('build_datasets:TrainRatio', 'trainRatio must lie in (0,1).');
end
if numel(y) < L
    error('build_datasets:ShortSignal', 'Input length must be >= windowLength.');
end

N = numel(y);
sampleIndices = L:N;
numCols = numel(sampleIndices);
X = zeros(L, numCols);
for col = 1:numCols
    idx = sampleIndices(col):-1:sampleIndices(col) - L + 1;
    X(:, col) = y(idx).';
end

[refValues, keptSampleIdx, refIndices] = delay_manager(u, sampleIndices, D, char(mode));
mask = ismember(sampleIndices, keptSampleIdx);
X = X(:, mask);
sampleIndices = keptSampleIdx;

numSamples = size(X, 2);
trainCount = max(1, floor(trainRatio * numSamples));
valCount = numSamples - trainCount;

train.X = X(:, 1:trainCount);
train.D = refValues(1:trainCount);
if valCount > 0
    val.X = X(:, trainCount + 1:end);
    val.D = refValues(trainCount + 1:end);
else
    val.X = [];
    val.D = [];
end

data = struct();
data.all = struct('X', X, 'D', refValues);
data.train = train;
data.val = val;
data.indices = struct( ...
    'sample', sampleIndices, ...
    'reference', refIndices);
data.meta = struct( ...
    'mode', mode, ...
    'delay', D, ...
    'windowLength', L, ...
    'trainRatio', trainRatio, ...
    'numSamples', numSamples);

end
