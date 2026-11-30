// gltest – compile + link GLSL programs with the real Apple OpenGL driver
// in a Legacy 2.1 context (the same context type LWJGL 2 / Minecraft 1.8.9 gets).
//
// Usage:
//   gltest --extensions          print GL_EXTENSIONS (one per line) and exit
//   gltest <manifest>            manifest lines: <name>\t<vsh path>\t<fsh path>
//
// Output per program: "PASS <name>" or "FAIL <name>" followed by indented logs.
// Exit code: number of failed programs (capped at 255).
#define GL_SILENCE_DEPRECATION
#include <OpenGL/OpenGL.h>
#include <OpenGL/gl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char *read_file(const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long n = ftell(f);
    fseek(f, 0, SEEK_SET);
    char *buf = malloc((size_t)n + 1);
    if (fread(buf, 1, (size_t)n, f) != (size_t)n) { fclose(f); free(buf); return NULL; }
    buf[n] = 0;
    fclose(f);
    return buf;
}

static void print_log(const char *prefix, const char *log) {
    if (!log || !*log) return;
    const char *p = log;
    while (*p) {
        const char *e = strchr(p, '\n');
        size_t len = e ? (size_t)(e - p) : strlen(p);
        if (len > 0) printf("    %s%.*s\n", prefix, (int)len, p);
        if (!e) break;
        p = e + 1;
    }
}

static GLuint compile(GLenum type, const char *path, int *ok) {
    char *src = read_file(path);
    if (!src) { printf("    [io] cannot read %s\n", path); *ok = 0; return 0; }
    GLuint s = glCreateShader(type);
    const char *srcs[1] = { src };
    glShaderSource(s, 1, srcs, NULL);
    glCompileShader(s);
    GLint status = 0, len = 0;
    glGetShaderiv(s, GL_COMPILE_STATUS, &status);
    glGetShaderiv(s, GL_INFO_LOG_LENGTH, &len);
    if (len > 1) {
        char *log = malloc((size_t)len);
        glGetShaderInfoLog(s, len, NULL, log);
        print_log(type == GL_VERTEX_SHADER ? "[vsh] " : "[fsh] ", log);
        free(log);
    }
    free(src);
    *ok = status == GL_TRUE;
    return s;
}

int main(int argc, char **argv) {
    CGLPixelFormatAttribute attrs[] = {
        kCGLPFAOpenGLProfile, (CGLPixelFormatAttribute)kCGLOGLPVersion_Legacy,
        kCGLPFAAccelerated, kCGLPFAColorSize, 24, kCGLPFADepthSize, 24, 0
    };
    CGLPixelFormatObj pf; GLint npf; CGLContextObj ctx;
    if (CGLChoosePixelFormat(attrs, &pf, &npf) != kCGLNoError || !pf) { fprintf(stderr, "no pixel format\n"); return 255; }
    if (CGLCreateContext(pf, NULL, &ctx) != kCGLNoError) { fprintf(stderr, "no context\n"); return 255; }
    CGLSetCurrentContext(ctx);

    if (argc == 2 && strcmp(argv[1], "--extensions") == 0) {
        const char *ext = (const char *)glGetString(GL_EXTENSIONS);
        for (const char *p = ext; *p; p++) putchar(*p == ' ' ? '\n' : *p);
        putchar('\n');
        return 0;
    }
    // Offscreen render: gltest --render out.ppm W H vsh fsh [name=v1,v2,...]...
    // Draws a fullscreen quad (texcoord 0..1), binds a random 256x256 RGBA noise texture to
    // "noisetex", sets float/vec uniforms from the arguments and writes a binary PPM.
    if (argc >= 7 && strcmp(argv[1], "--render") == 0) {
        int W = atoi(argv[3]), H = atoi(argv[4]);
        int vok = 0, fok = 0;
        GLuint vs = compile(GL_VERTEX_SHADER, argv[5], &vok), fs = compile(GL_FRAGMENT_SHADER, argv[6], &fok);
        if (!vok || !fok) return 1;
        GLuint p = glCreateProgram();
        glAttachShader(p, vs); glAttachShader(p, fs); glLinkProgram(p);
        GLint st = 0; glGetProgramiv(p, GL_LINK_STATUS, &st);
        if (!st) { char log[4096]; glGetProgramInfoLog(p, sizeof log, NULL, log); print_log("[link] ", log); return 1; }
        GLuint fbo, rb; glGenFramebuffersEXT(1, &fbo); glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, fbo);
        glGenRenderbuffersEXT(1, &rb); glBindRenderbufferEXT(GL_RENDERBUFFER_EXT, rb);
        glRenderbufferStorageEXT(GL_RENDERBUFFER_EXT, GL_RGBA8, W, H);
        glFramebufferRenderbufferEXT(GL_FRAMEBUFFER_EXT, GL_COLOR_ATTACHMENT0_EXT, GL_RENDERBUFFER_EXT, rb);
        glViewport(0, 0, W, H);
        glUseProgram(p);
        // noise texture, deterministic
        unsigned char *noise = malloc(256 * 256 * 4); unsigned int seed = 12345;
        for (int i = 0; i < 256 * 256 * 4; i++) { seed = seed * 1103515245u + 12345u; noise[i] = (unsigned char)(seed >> 16); }
        GLuint tex; glGenTextures(1, &tex); glActiveTexture(GL_TEXTURE1); glBindTexture(GL_TEXTURE_2D, tex);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, 256, 256, 0, GL_RGBA, GL_UNSIGNED_BYTE, noise);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_REPEAT); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_REPEAT);
        GLint loc = glGetUniformLocation(p, "noisetex"); if (loc >= 0) glUniform1i(loc, 1);
        for (int a = 7; a < argc; a++) {
            char name[128]; float v[16]; int n = 0;
            const char *eq = strchr(argv[a], '='); if (!eq) continue;
            snprintf(name, sizeof name, "%.*s", (int)(eq - argv[a]), argv[a]);
            for (const char *q = eq + 1; *q && n < 16; ) { v[n++] = strtof(q, (char **)&q); if (*q == ',') q++; else break; }
            loc = glGetUniformLocation(p, name);
            if (loc < 0) { printf("    [warn] uniform %s not active\n", name); continue; }
            if (n == 1) glUniform1f(loc, v[0]); else if (n == 2) glUniform2fv(loc, 1, v);
            else if (n == 3) glUniform3fv(loc, 1, v); else if (n == 4) glUniform4fv(loc, 1, v);
            else if (n == 16) glUniformMatrix4fv(loc, 1, GL_FALSE, v);
        }
        glClearColor(1, 0, 1, 1); glClear(GL_COLOR_BUFFER_BIT);
        glBegin(GL_QUADS);
        glTexCoord2f(0, 0); glVertex2f(-1, -1); glTexCoord2f(1, 0); glVertex2f(1, -1);
        glTexCoord2f(1, 1); glVertex2f(1, 1);   glTexCoord2f(0, 1); glVertex2f(-1, 1);
        glEnd(); glFinish();
        unsigned char *px = malloc((size_t)W * H * 4);
        glReadPixels(0, 0, W, H, GL_RGBA, GL_UNSIGNED_BYTE, px);
        FILE *o = fopen(argv[2], "wb"); fprintf(o, "P6\n%d %d\n255\n", W, H);
        for (int y = H - 1; y >= 0; y--) for (int x = 0; x < W; x++) fwrite(px + ((size_t)y * W + x) * 4, 1, 3, o);
        fclose(o);
        printf("rendered %s\n", argv[2]);
        return 0;
    }
    if (argc != 2) { fprintf(stderr, "usage: gltest <manifest> | --extensions | --render ...\n"); return 255; }

    printf("# %s | %s | GLSL %s\n", glGetString(GL_RENDERER), glGetString(GL_VERSION),
           glGetString(GL_SHADING_LANGUAGE_VERSION));
    FILE *m = fopen(argv[1], "r");
    if (!m) { fprintf(stderr, "cannot open manifest\n"); return 255; }
    char line[4096]; int failed = 0, total = 0;
    while (fgets(line, sizeof line, m)) {
        line[strcspn(line, "\r\n")] = 0;
        if (!*line || *line == '#') continue;
        char *name = strtok(line, "\t"), *vp = strtok(NULL, "\t"), *fp = strtok(NULL, "\t");
        if (!name || !vp || !fp) continue;
        total++;
        int vok = 0, fok = 0, lok = 0;
        GLuint vs = compile(GL_VERTEX_SHADER, vp, &vok);
        GLuint fs = compile(GL_FRAGMENT_SHADER, fp, &fok);
        if (vok && fok) {
            GLuint p = glCreateProgram();
            glAttachShader(p, vs); glAttachShader(p, fs);
            // OptiFine binds these attribute names; bind them like it does so linking is realistic.
            glBindAttribLocation(p, 10, "mc_Entity");
            glBindAttribLocation(p, 11, "mc_midTexCoord");
            glBindAttribLocation(p, 12, "at_tangent");
            glLinkProgram(p);
            GLint st = 0, len = 0;
            glGetProgramiv(p, GL_LINK_STATUS, &st);
            glGetProgramiv(p, GL_INFO_LOG_LENGTH, &len);
            if (len > 1) { char *log = malloc((size_t)len); glGetProgramInfoLog(p, len, NULL, log); print_log("[link] ", log); free(log); }
            lok = st == GL_TRUE;
            if (lok) {
                glValidateProgram(p);
                GLint n = 0; glGetProgramiv(p, GL_ACTIVE_UNIFORMS, &n);
                GLint samplers = 0;
                for (GLint i = 0; i < n; i++) {
                    char un[256]; GLint sz; GLenum ty;
                    glGetActiveUniform(p, (GLuint)i, sizeof un, NULL, &sz, &ty, un);
                    if (ty == GL_SAMPLER_2D || ty == GL_SAMPLER_2D_SHADOW || ty == GL_SAMPLER_3D) samplers += sz;
                }
                if (samplers > 16) { printf("    [lim] %d active samplers > 16 texture units\n", samplers); lok = 0; }
            }
            glDeleteProgram(p);
        }
        if (vs) glDeleteShader(vs);
        if (fs) glDeleteShader(fs);
        int ok = vok && fok && lok;
        if (!ok) failed++;
        printf("%s %s\n", ok ? "PASS" : "FAIL", name);
        fflush(stdout);
    }
    fclose(m);
    printf("# %d/%d passed\n", total - failed, total);
    return failed > 255 ? 255 : failed;
}
