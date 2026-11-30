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
    if (argc != 2) { fprintf(stderr, "usage: gltest <manifest> | --extensions\n"); return 255; }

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
