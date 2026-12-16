%% Configure the packed RGB888 fixture
hsize = 640;
vsize = 480;
bytesPerPixel = 3;

expectedNumBytes = hsize * vsize * bytesPerPixel;
inputRawFile = "rgb888_640_480_raw.raw";

%% Read original RGB888 raw file
fid = fopen(inputRawFile, "rb");
assert(fid ~= -1, "could not open input raw file: %s", inputRawFile);

rawBytes = fread(fid, expectedNumBytes, "uint8=>uint8");
fclose(fid);

assert(numel(rawBytes) == expectedNumBytes, ...
    "Input raw file size mismatch. Expected %d bytes, got %d bytes.", ...
    expectedNumBytes, numel(rawBytes));

%% Reshape byte stream into [R G B] rows
rgbLinear = reshape(rawBytes, bytesPerPixel, []).';
R = rgbLinear(:, 1);
G = rgbLinear(:, 2);
B = rgbLinear(:, 3);

%% MATLAB fixed-point grayscale calculation
% RTL equation:
%   gray = floor((77R + 150G + 29B) / 256)
%
% This matches:
%   gray = sum[15:8]
%
% Use fi to model unsigned fixed-point arithmetic.
R_fi = fi(R, 0, 8, 0);
G_fi = fi(G, 0, 8, 0);
B_fi = fi(B, 0, 8, 0);
coefR = fi(77,  0, 8, 0);
coefG = fi(150, 0, 8, 0);
coefB = fi(29,  0, 8, 0);

% Product widths:
% 8-bit pixel x 8-bit coefficient can require up to 16 bits.
prodR = fi(R_fi .* coefR, 0, 16, 0);
prodG = fi(G_fi .* coefG, 0, 16, 0);
prodB = fi(B_fi .* coefB, 0, 16, 0);
% Sum maximum:
% 255 * (77 + 150 + 29) = 255 * 256 = 65280
% Fits in unsigned 16-bit.
sum_fi = fi(prodR + prodG + prodB, 0, 16, 0);
% Divide by 256 using right shift by 8 bits.
% Equivalent to RTL sum(15 downto 8).
grayFi = bitsra(sum_fi, 8);
grayFi = fi(grayFi, 0, 8, 0);
grayMatlab = uint8(grayFi);
% Build MATLAB grayscale RGB888 image
grayMatlabRgbLinear = [grayMatlab, grayMatlab, grayMatlab];
%% Convert linear arrays into display images
% raw layout is row-major:
% pixel(0,0), pixel(0,1), ..., pixel(0,639), pixel(1,0), ...
%
% MATLAB images are [row, column, channel].
matlabGrayRgbImg = reshape(grayMatlabRgbLinear, [hsize, vsize, 3]);
matlabGrayRgbImg = permute(matlabGrayRgbImg, [2, 1, 3]);

%% Compute Sobel gradients over the image interior
cfg.hsize = 640;
cfg.vsize = 480;
cfg.pixel_width_din = 8;
% Compute Sobel Magnitude Value
% Sobel output image
cfg.graident_dout = cfg.pixel_width_din + 3;
cfg.sobel_dout = cfg.pixel_width_din + 4;
% Cast full grayscale image once to signed gradient width
grayFi = matlabGrayRgbImg(:,:,1);
grayS = fi(grayFi, 1, cfg.graident_dout, 0);

% Extract 3x3 shifted image regions
p00 = grayS(1:end-2, 1:end-2);
p01 = grayS(1:end-2, 2:end-1);
p02 = grayS(1:end-2, 3:end);

p10 = grayS(2:end-1, 1:end-2);
p12 = grayS(2:end-1, 3:end);

p20 = grayS(3:end, 1:end-2);
p21 = grayS(3:end, 2:end-1);
p22 = grayS(3:end, 3:end);

% Sobel convolution
gx = fi( ...
    -p00 + p02 ...
    - bitsll(p10, 1) + bitsll(p12, 1) ...
    - p20 + p22, ...
    1, cfg.graident_dout, 0);

gy = fi( ...
     p00 + bitsll(p01, 1) + p02 ...
    -p20 - bitsll(p21, 1) - p22, ...
    1, cfg.graident_dout, 0);

% Magnitude approximation
absGx = fi(abs(gx), 0, cfg.graident_dout, 0);
absGy = fi(abs(gy), 0, cfg.graident_dout, 0);

mag = fi(absGx + absGy, 0, cfg.sobel_dout, 0);

sobelFi = fi(zeros(cfg.vsize, cfg.hsize), 0, cfg.pixel_width_din, 0);
sobelCenter = bitsra(mag, cfg.sobel_dout - cfg.pixel_width_din);
sobelFi(2:end-1, 2:end-1) = fi(sobelCenter, 0, cfg.pixel_width_din, 0);

sobelImage = uint8(sobelFi);
figure;
imshow(sobelImage);
title('Sobel Output: 8 MSBs of Q12 Magnitude');

%% Threshold the unscaled magnitude and retain the zero border
threshold_q12 = 200;

edgeCenter = mag > threshold_q12;

sobelThresh = zeros(cfg.vsize, cfg.hsize, 'uint8');
sobelThresh(2:end-1, 2:end-1) = uint8(edgeCenter) * 255;

figure;
imshow(sobelThresh);
title(sprintf('Sobel Thresholded, threshold = %d', threshold_q12));