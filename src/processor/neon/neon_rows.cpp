/**
 * @file neon_rows.cpp
 * @brief AArch64 NEON row kernels for fixed-point grayscale and Sobel.
 */
#include "dlp_rows.hpp"

#include <arm_neon.h>

namespace processor {
namespace {

// Grayscale uses 16 RGB pixels per load and two groups of eight widened sums.
void grayscale_row(const std::uint8_t* rgb, std::uint8_t* gray, int columns) {
    constexpr int lanes = 16;
    const auto red = vdupq_n_u8(grayscale_red);
    const auto green = vdupq_n_u8(grayscale_green);
    const auto blue = vdupq_n_u8(grayscale_blue);
    int col = 0;
    for (; col <= columns - lanes; col += lanes) {
        const auto pixels = vld3q_u8(rgb + static_cast<std::size_t>(col) * rgb_bytes_per_pixel);
        // 255 * (77 + 150 + 29) = 65280, so neither half can overflow uint16.
        auto low = vmull_u8(vget_low_u8(pixels.val[0]), vget_low_u8(red));
        low = vmlal_u8(low, vget_low_u8(pixels.val[1]), vget_low_u8(green));
        low = vmlal_u8(low, vget_low_u8(pixels.val[2]), vget_low_u8(blue));
        auto high = vmull_high_u8(pixels.val[0], red);
        high = vmlal_high_u8(high, pixels.val[1], green);
        high = vmlal_high_u8(high, pixels.val[2], blue);
        vst1q_u8(gray + col, vshrn_high_n_u16(vshrn_n_u16(low, grayscale_shift),
                                             high, grayscale_shift));
    }

    // Finish a partial vector with the shared scalar grayscale rule.
    for (; col < columns; ++col) {
        gray[col] = grayscale_pixel(rgb + static_cast<std::size_t>(col) * rgb_bytes_per_pixel);
    }
}

// Sobel uses one independent 3 x 3 window per signed 16-bit lane.
void sobel_interior(const std::uint8_t* top, const std::uint8_t* middle,
                    const std::uint8_t* bottom, std::uint8_t* sobel,
                    std::uint8_t* edges, int columns) {
    constexpr int lanes = 8;
    const auto threshold = vdupq_n_u16(sobel_threshold);
    int col = 1;
    // The last vector lane needs its right-hand neighbor inside this row.
    for (; col <= columns - lanes - 1; col += lanes) {
        const auto tl = vld1_u8(top + col - 1);
        const auto tc = vld1_u8(top + col);
        const auto tr = vld1_u8(top + col + 1);
        const auto ml = vld1_u8(middle + col - 1);
        const auto mr = vld1_u8(middle + col + 1);
        const auto bl = vld1_u8(bottom + col - 1);
        const auto bc = vld1_u8(bottom + col);
        const auto br = vld1_u8(bottom + col + 1);

        // Each side sum is at most 1020. Reinterpret those nonnegative
        // sums before subtraction to preserve the signed gradient convention.
        const auto left = vaddq_u16(vaddl_u8(tl, bl), vshll_n_u8(ml, 1));
        const auto right = vaddq_u16(vaddl_u8(tr, br), vshll_n_u8(mr, 1));
        const auto upper = vaddq_u16(vaddl_u8(tl, tr), vshll_n_u8(tc, 1));
        const auto lower = vaddq_u16(vaddl_u8(bl, br), vshll_n_u8(bc, 1));
        const auto gx = vsubq_s16(vreinterpretq_s16_u16(right), vreinterpretq_s16_u16(left));
        const auto gy = vsubq_s16(vreinterpretq_s16_u16(upper), vreinterpretq_s16_u16(lower));
        const auto magnitude = vreinterpretq_u16_s16(vaddq_s16(vabsq_s16(gx), vabsq_s16(gy)));
        vst1_u8(sobel + col, vshrn_n_u16(magnitude, sobel_shift));
        // A true lane is all ones, so narrowing yields the required byte value 255.
        vst1_u8(edges + col, vmovn_u16(vcgtq_u16(magnitude, threshold)));
    }

    // Stop the scalar tail before the right border, which the caller clears.
    for (; col < columns - 1; ++col) {
        const auto left = col - 1;
        const auto magnitude = sobel_magnitude(top + left, middle + left, bottom + left);
        sobel[col] = scale_sobel(magnitude);
        edges[col] = threshold_sobel(magnitude);
    }
}

} // namespace

const DlpRows neon_rows{grayscale_row, sobel_interior};

} // namespace processor
