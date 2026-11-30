/*
 * mfa_free.cu  --  multiple-emitter MLE fitting with free intensities
 *
 * One GPU thread fits one square sub-region (sz x sz pixels, sz <= MAXSZ) with
 * N = 1, 2, ... nmax symmetric 2D Gaussian emitters (pixel-integrated, fixed
 * PSF sigma) plus one shared background, by Poisson maximum likelihood.
 * Parameters per emitter: x, y, intensity I. Model selection: emitter N+1 is
 * kept only if the nested log-likelihood ratio test 2*(LL_{N+1} - LL_N) ~
 * chi-square(3 dof) gives p < pthr, every emitter has I >= minI, no two
 * emitters are closer than minsep, and all emitters lie inside the region.
 *
 * Based on the multiple-emitter method of
 *   F Huang, SL Schwartz, JM Byars, KA Lidke (2011) Simultaneous multiple-
 *   emitter fitting for single molecule super-resolution imaging.
 *   Biomed Opt Express 2:1377.
 * and on the structure of the CUDA kernels in smite
 * (https://github.com/LidkeLab/smite, MIT License, Copyright (c) 2020
 * Keith A. Lidke): kernel_gaussMFA, kernel_MLEFit_XYNB_ and GPUgaussLib.cuh.
 * Differences from kernel_gaussMFA: intensities are fitted rather than fixed,
 * model selection is a nested likelihood-ratio test rather than the
 * goodness-of-fit p-value, minimum intensity / separation constraints, CRLB
 * output, and pixel centres at integer coordinates.
 *
 * Data layout (as a MATLAB sz x sz x Nfits single array): pixel (row r,
 * column c) of fit k is data[k*sz*sz + c*sz + r]. Output coordinates are
 * 0-based within the region, x = column, y = row, pixel centres at integers.
 *
 * Outputs (all Nfits x NP, fit-major: value j of fit k at [k*NP + j],
 * NP = 3*nmax + 1): P = [x1 y1 I1 x2 y2 I2 ... bg], CRLB = variances of the
 * same; plus Nout (emitters kept, 0 = none), LL (log-likelihood of the kept
 * model, up to a data-only constant), and Wout / dWout (Nfits x nmax): the
 * PSF width of each kept emitter and its CRLB (std), each measured afterwards
 * by refitting that emitter's x, y, I and width with the other emitters and
 * the background held fixed (the widths do not affect the model selection).
 */

#define MAXN 5
#define MAXP (3 * MAXN + 1)
#define MAXSZ 11
#define SQRT2PI 2.5066282746310002f

__device__ float intg(const int i, const float x, const float s)
{   // fraction of a unit Gaussian (centre x, width s) falling in pixel i (i-0.5 .. i+0.5)
    const float k = 0.70710678118654752f / s;
    return 0.5f * (erff((i - x + 0.5f) * k) - erff((i - x - 0.5f) * k));
}

__device__ void dintg(const int i, const float x, const float s, float *d1, float *d2)
{   // first and second derivatives of intg with respect to x
    const float u = i + 0.5f - x, v = i - 0.5f - x;
    const float a = expf(-0.5f * u * u / (s * s)), b = expf(-0.5f * v * v / (s * s));
    *d1 = -(a - b) / (SQRT2PI * s);
    *d2 = -(a * u - b * v) / (SQRT2PI * s * s * s);
}

__device__ float loglik(const float *d, const int sz, const float s, const int n, const float *th)
{
    float LL = 0.0f;
    for (int c = 0; c < sz; c++) for (int r = 0; r < sz; r++) {
        float mu = th[3 * n];
        for (int k = 0; k < n; k++) mu += th[3*k+2] * intg(c, th[3*k], s) * intg(r, th[3*k+1], s);
        mu = fmaxf(mu, 1e-4f);
        LL += d[c * sz + r] * logf(mu) - mu;
    }
    return LL;
}

__device__ void mlefit(const float *d, const int sz, const float s, const int n, float *th, const int iters)
{   // Newton-Raphson with diagonal Hessian (as in smite's MLE kernels); th = [x y I]*n, bg
    const float lo = -0.5f, hi = sz - 0.5f;
    for (int it = 0; it < iters; it++) {
        float g[MAXP], h[MAXP];
        for (int j = 0; j <= 3 * n; j++) { g[j] = 0.0f; h[j] = 0.0f; }
        for (int c = 0; c < sz; c++) for (int r = 0; r < sz; r++) {
            float px[MAXN], py[MAXN], dx1[MAXN], dx2[MAXN], dy1[MAXN], dy2[MAXN];
            float mu = th[3 * n];
            for (int k = 0; k < n; k++) {
                px[k] = intg(c, th[3*k], s); py[k] = intg(r, th[3*k+1], s);
                dintg(c, th[3*k], s, &dx1[k], &dx2[k]); dintg(r, th[3*k+1], s, &dy1[k], &dy2[k]);
                mu += th[3*k+2] * px[k] * py[k];
            }
            mu = fmaxf(mu, 1e-4f);
            const float dat = d[c * sz + r];
            const float cf = fminf(dat / mu - 1.0f, 1e4f), df = fminf(dat / (mu * mu), 1e4f);
            for (int k = 0; k < n; k++) {
                const float I = th[3*k+2];
                const float ux = I * dx1[k] * py[k], uxx = I * dx2[k] * py[k];
                const float uy = I * px[k] * dy1[k], uyy = I * px[k] * dy2[k];
                const float uI = px[k] * py[k];
                g[3*k]   += ux * cf; h[3*k]   += uxx * cf - ux * ux * df;
                g[3*k+1] += uy * cf; h[3*k+1] += uyy * cf - uy * uy * df;
                g[3*k+2] += uI * cf; h[3*k+2] += -uI * uI * df;
            }
            g[3*n] += cf; h[3*n] += -df;
        }
        for (int k = 0; k < n; k++) {
            for (int q = 0; q < 2; q++) {
                const int j = 3*k + q;
                float step = (h[j] < 0.0f) ? -g[j] / h[j] : 0.1f * copysignf(1.0f, g[j]);
                th[j] = fminf(fmaxf(th[j] + fminf(fmaxf(step, -1.0f), 1.0f), lo - 1.0f), hi + 1.0f);
            }
            const int j = 3*k + 2;
            const float maxI = fmaxf(0.5f * th[j], 20.0f);
            float step = (h[j] < 0.0f) ? -g[j] / h[j] : 0.0f;
            th[j] = fmaxf(th[j] + 0.7f * fminf(fmaxf(step, -maxI), maxI), 1.0f);
        }
        float step = (h[3*n] < 0.0f) ? -g[3*n] / h[3*n] : 0.0f;
        th[3*n] = fmaxf(th[3*n] + fminf(fmaxf(step, -2.0f), 2.0f), 0.01f);
    }
}

__device__ void crlb(const float *d, const int sz, const float s, const int n, const float *th, float *var)
{   // Cramer-Rao lower bounds: diagonal of the inverse Fisher information
    const int np = 3 * n + 1;
    float F[MAXP * MAXP], A[MAXP * 2 * MAXP];
    for (int j = 0; j < np * np; j++) F[j] = 0.0f;
    for (int c = 0; c < sz; c++) for (int r = 0; r < sz; r++) {
        float du[MAXP];
        float mu = th[3 * n];
        for (int k = 0; k < n; k++) {
            float px = intg(c, th[3*k], s), py = intg(r, th[3*k+1], s), dx1, dx2, dy1, dy2;
            dintg(c, th[3*k], s, &dx1, &dx2); dintg(r, th[3*k+1], s, &dy1, &dy2);
            du[3*k] = th[3*k+2] * dx1 * py; du[3*k+1] = th[3*k+2] * px * dy1; du[3*k+2] = px * py;
            mu += th[3*k+2] * px * py;
        }
        du[3*n] = 1.0f;
        mu = fmaxf(mu, 1e-4f);
        for (int a = 0; a < np; a++) for (int b = 0; b < np; b++) F[a*np + b] += du[a] * du[b] / mu;
    }
    // Gauss-Jordan inversion with partial pivoting, [F | I] -> [I | inv(F)]
    const int w = 2 * np;
    for (int a = 0; a < np; a++) for (int b = 0; b < w; b++)
        A[a*w + b] = (b < np) ? F[a*np + b] : ((b - np == a) ? 1.0f : 0.0f);
    for (int col = 0; col < np; col++) {
        int piv = col; float best = fabsf(A[col*w + col]);
        for (int a = col + 1; a < np; a++) if (fabsf(A[a*w + col]) > best) { best = fabsf(A[a*w + col]); piv = a; }
        if (best < 1e-20f) { for (int j = 0; j < np; j++) var[j] = 1e10f; return; }
        if (piv != col) for (int b = 0; b < w; b++) { float t = A[col*w + b]; A[col*w + b] = A[piv*w + b]; A[piv*w + b] = t; }
        const float inv = 1.0f / A[col*w + col];
        for (int b = 0; b < w; b++) A[col*w + b] *= inv;
        for (int a = 0; a < np; a++) if (a != col) {
            const float f = A[a*w + col];
            if (f != 0.0f) for (int b = 0; b < w; b++) A[a*w + b] -= f * A[col*w + b];
        }
    }
    for (int j = 0; j < np; j++) var[j] = A[j*w + np + j];
}

__device__ void dintg_s(const int i, const float x, const float s, float *d1, float *d2)
{   // first and second derivatives of intg with respect to the width s
    const float u = i + 0.5f - x, v = i - 0.5f - x;
    const float eu = expf(-0.5f * u * u / (s * s)), ev = expf(-0.5f * v * v / (s * s));
    *d1 = -(u * eu - v * ev) / (SQRT2PI * s * s);
    *d2 = (u * eu * (2.0f / (s*s*s) - u*u / (s*s*s*s*s)) - v * ev * (2.0f / (s*s*s) - v*v / (s*s*s*s*s))) / SQRT2PI;
}

__device__ void widthfit(const float *d, const int sz, const float s0, const int n, const float *th,
                         const int k, const int iters, float *sk, float *dsk)
{   // width of emitter k: fit (x, y, I, s) of emitter k and the background, with the
    // other emitters held at their fitted values. Returns the width and its CRLB (std).
    const int NW = 5;
    float t[NW] = {th[3*k], th[3*k+1], th[3*k+2], s0, th[3*n]};
    for (int it = 0; it <= iters; it++) {
        float g[NW] = {0, 0, 0, 0, 0}, h[NW] = {0, 0, 0, 0, 0}, F[NW*NW];
        for (int j = 0; j < NW*NW; j++) F[j] = 0.0f;
        for (int c = 0; c < sz; c++) for (int r = 0; r < sz; r++) {
            float mu = t[4];
            for (int q = 0; q < n; q++) if (q != k) mu += th[3*q+2] * intg(c, th[3*q], s0) * intg(r, th[3*q+1], s0);
            const float px = intg(c, t[0], t[3]), py = intg(r, t[1], t[3]);
            float dx1, dx2, dy1, dy2, sx1, sx2, sy1, sy2;
            dintg(c, t[0], t[3], &dx1, &dx2); dintg(r, t[1], t[3], &dy1, &dy2);
            dintg_s(c, t[0], t[3], &sx1, &sx2); dintg_s(r, t[1], t[3], &sy1, &sy2);
            mu = fmaxf(mu + t[2] * px * py, 1e-4f);
            const float u[NW] = {t[2]*dx1*py, t[2]*px*dy1, px*py, t[2]*(sx1*py + px*sy1), 1.0f};
            const float uu[NW] = {t[2]*dx2*py, t[2]*px*dy2, 0.0f, t[2]*(sx2*py + 2.0f*sx1*sy1 + px*sy2), 0.0f};
            const float dat = d[c * sz + r];
            const float cf = fminf(dat / mu - 1.0f, 1e4f), df = fminf(dat / (mu * mu), 1e4f);
            for (int j = 0; j < NW; j++) { g[j] += u[j] * cf; h[j] += uu[j] * cf - u[j] * u[j] * df; }
            for (int a = 0; a < NW; a++) for (int b = 0; b < NW; b++) F[NW*a + b] += u[a] * u[b] / mu;
        }
        if (it == iters) {  // CRLB of s: (inverse Fisher)[3][3] by Gauss-Jordan
            const int w = 2 * NW;
            float A[2 * NW * NW];
            for (int a = 0; a < NW; a++) for (int b = 0; b < w; b++) A[w*a + b] = (b < NW) ? F[NW*a + b] : ((b - NW == a) ? 1.0f : 0.0f);
            for (int col = 0; col < NW; col++) {
                int piv = col;
                for (int a = col + 1; a < NW; a++) if (fabsf(A[w*a + col]) > fabsf(A[w*piv + col])) piv = a;
                if (fabsf(A[w*piv + col]) < 1e-20f) { *dsk = 1e5f; *sk = t[3]; return; }
                if (piv != col) for (int b = 0; b < w; b++) { float tmp = A[w*col + b]; A[w*col + b] = A[w*piv + b]; A[w*piv + b] = tmp; }
                const float inv = 1.0f / A[w*col + col];
                for (int b = 0; b < w; b++) A[w*col + b] *= inv;
                for (int a = 0; a < NW; a++) if (a != col) { const float f = A[w*a + col]; for (int b = 0; b < w; b++) A[w*a + b] -= f * A[w*col + b]; }
            }
            *sk = t[3]; *dsk = sqrtf(fmaxf(A[w*3 + NW + 3], 0.0f));
            return;
        }
        const float lim[NW] = {1.0f, 1.0f, fmaxf(0.5f * t[2], 20.0f), 0.2f * s0, 2.0f};
        for (int j = 0; j < NW; j++) {
            float step = (h[j] < 0.0f) ? -g[j] / h[j] : 0.0f;
            t[j] += (j == 2 ? 0.7f : 1.0f) * fminf(fmaxf(step, -lim[j]), lim[j]);
        }
        t[2] = fmaxf(t[2], 1.0f);
        t[3] = fminf(fmaxf(t[3], 0.3f * s0), 3.0f * s0);
        t[4] = fmaxf(t[4], 0.01f);
    }
}

__device__ float chi2sf3(const float x)
{   // P(chi-square with 3 degrees of freedom > x)
    if (x <= 0.0f) return 1.0f;
    return erfcf(sqrtf(0.5f * x)) + sqrtf(2.0f * x / 3.14159265358979f) * expf(-0.5f * x);
}

__device__ bool acceptable(const int n, const float *th, const int sz, const float minI, const float minsep)
{
    for (int k = 0; k < n; k++) {
        if (th[3*k+2] < minI) return false;
        if (th[3*k] < -0.5f || th[3*k] > sz - 0.5f || th[3*k+1] < -0.5f || th[3*k+1] > sz - 0.5f) return false;
        for (int q = k + 1; q < n; q++) {
            const float dx = th[3*k] - th[3*q], dy = th[3*k+1] - th[3*q+1];
            if (dx*dx + dy*dy < minsep * minsep) return false;
        }
    }
    return true;
}

extern "C" __global__ void mfa_free(const float *data, const int sz, const float sigma, const int iters,
        const int nmax_in, const float pthr, const float minI, const float minsep,
        float *P, float *CRLB, float *Nout, float *LLout, float *Wout, float *dWout, const int Nfits)
{
    const int fit = blockIdx.x * blockDim.x + threadIdx.x;
    if (fit >= Nfits || sz > MAXSZ) return;
    const int nmax = min(nmax_in, MAXN);
    const int NP = 3 * nmax + 1;
    const float *d = data + (size_t)fit * sz * sz;

    // starting values for one emitter: background = smallest 3x3 mean, centre of mass of the rest
    float bg = 1e10f;
    for (int c = 1; c < sz - 1; c++) for (int r = 1; r < sz - 1; r++) {
        float m = 0.0f;
        for (int a = -1; a <= 1; a++) for (int b = -1; b <= 1; b++) m += d[(c+a)*sz + r+b];
        bg = fminf(bg, m / 9.0f);
    }
    bg = fmaxf(bg, 0.01f);
    float sx = 0.0f, sy = 0.0f, st = 0.0f;
    for (int c = 0; c < sz; c++) for (int r = 0; r < sz; r++) {
        const float v = fmaxf(d[c*sz + r] - bg, 0.0f);
        sx += v * c; sy += v * r; st += v;
    }
    float th[MAXP], best[MAXP];
    th[0] = (st > 0.0f) ? sx / st : 0.5f * (sz - 1); th[1] = (st > 0.0f) ? sy / st : 0.5f * (sz - 1);
    th[2] = fmaxf(st, 10.0f); th[3] = bg;
    mlefit(d, sz, sigma, 1, th, iters);
    float LL = loglik(d, sz, sigma, 1, th);
    int nbest = acceptable(1, th, sz, minI, minsep) ? 1 : 0;
    for (int j = 0; j < 4; j++) best[j] = th[j];
    float LLbest = LL;

    for (int n = 2; n <= nmax && nbest == n - 1; n++) {
        // start from the (n-1)-emitter fit; add an emitter at the largest 3x3 residual
        float tn[MAXP];
        for (int k = 0; k < n - 1; k++) for (int q = 0; q < 3; q++) tn[3*k+q] = best[3*k+q];
        tn[3*n] = best[3*(n-1)];
        float rmax = -1e10f; int cbest = sz / 2, rbest = sz / 2;
        for (int c = 1; c < sz - 1; c++) for (int r = 1; r < sz - 1; r++) {
            float res = 0.0f;
            for (int a = -1; a <= 1; a++) for (int b = -1; b <= 1; b++) {
                float mu = tn[3*n];
                for (int k = 0; k < n - 1; k++) mu += tn[3*k+2] * intg(c+a, tn[3*k], sigma) * intg(r+b, tn[3*k+1], sigma);
                res += d[(c+a)*sz + r+b] - mu;
            }
            if (res > rmax) { rmax = res; cbest = c; rbest = r; }
        }
        float nx = cbest, ny = rbest;
        // "push": keep the new emitter at least 0.5 px from its nearest neighbour
        for (int k = 0; k < n - 1; k++) {
            float dx = nx - tn[3*k], dy = ny - tn[3*k+1], dd = sqrtf(dx*dx + dy*dy);
            if (dd < 0.5f) {
                if (dd < 1e-3f) { dx = 1.0f; dy = 0.0f; dd = 1.0f; }
                nx = tn[3*k] + 0.5f * dx / dd; ny = tn[3*k+1] + 0.5f * dy / dd;
            }
        }
        tn[3*(n-1)] = nx; tn[3*(n-1)+1] = ny;
        tn[3*(n-1)+2] = fmaxf(rmax / 0.6f, minI); // ~60% of a PSF (sigma ~1 px) falls in 3x3 pixels
        mlefit(d, sz, sigma, n, tn, iters);
        const float LLn = loglik(d, sz, sigma, n, tn);
        const float p = chi2sf3(2.0f * (LLn - LLbest));
        if (p < pthr && acceptable(n, tn, sz, minI, minsep)) {
            nbest = n; LLbest = LLn;
            for (int j = 0; j <= 3 * n; j++) best[j] = tn[j];
        }
    }

    float var[MAXP];
    for (int j = 0; j < NP; j++) { P[(size_t)fit*NP + j] = 0.0f; CRLB[(size_t)fit*NP + j] = 0.0f; }
    for (int k = 0; k < nmax; k++) { Wout[(size_t)fit*nmax + k] = 0.0f; dWout[(size_t)fit*nmax + k] = 0.0f; }
    if (nbest > 0) {
        // width of each emitter, measured separately (does not affect the model selection)
        for (int k = 0; k < nbest; k++) {
            float sk, dsk;
            widthfit(d, sz, sigma, nbest, best, k, iters, &sk, &dsk);
            Wout[(size_t)fit*nmax + k] = sk; dWout[(size_t)fit*nmax + k] = dsk;
        }
        crlb(d, sz, sigma, nbest, best, var);
        for (int j = 0; j < 3 * nbest; j++) { P[(size_t)fit*NP + j] = best[j]; CRLB[(size_t)fit*NP + j] = var[j]; }
        P[(size_t)fit*NP + NP - 1] = best[3 * nbest]; CRLB[(size_t)fit*NP + NP - 1] = var[3 * nbest];
    } else {
        P[(size_t)fit*NP + NP - 1] = best[3];
    }
    Nout[fit] = (float)nbest;
    LLout[fit] = LLbest;
}
