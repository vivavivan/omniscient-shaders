#define GL_SILENCE_DEPRECATION
#include <OpenGL/OpenGL.h>
#include <OpenGL/gl.h>
#include <OpenGL/glext.h>
#include <stdio.h>
#include <string.h>
static void pi(const char*n, GLenum e){GLint v[2]={-1,-1}; glGetIntegerv(e,v); printf("%-40s %d\n",n,v[0]);}
static int test(const char*label, GLenum type, const char*src){
  GLuint s=glCreateShader(type); glShaderSource(s,1,&src,NULL); glCompileShader(s);
  GLint ok; glGetShaderiv(s,GL_COMPILE_STATUS,&ok); char log[2048]=""; glGetShaderInfoLog(s,2048,NULL,log);
  printf("[%s] %s %s", ok?"OK  ":"FAIL", label, ok?"\n":"\n"); if(!ok||log[0]) printf("      %s\n",log);
  glDeleteShader(s); return ok;
}
int main(){
  CGLPixelFormatAttribute a[]={kCGLPFAOpenGLProfile,(CGLPixelFormatAttribute)kCGLOGLPVersion_Legacy,kCGLPFAAccelerated,kCGLPFAColorSize,24,kCGLPFADepthSize,24,0};
  CGLPixelFormatObj pf; GLint n; CGLChoosePixelFormat(a,&pf,&n); CGLContextObj c; CGLCreateContext(pf,NULL,&c); CGLSetCurrentContext(c);
  printf("VENDOR   %s\nRENDERER %s\nVERSION  %s\nGLSL     %s\n",glGetString(GL_VENDOR),glGetString(GL_RENDERER),glGetString(GL_VERSION),glGetString(GL_SHADING_LANGUAGE_VERSION));
  pi("MAX_TEXTURE_IMAGE_UNITS (frag)",GL_MAX_TEXTURE_IMAGE_UNITS);
  pi("MAX_VERTEX_TEXTURE_IMAGE_UNITS",GL_MAX_VERTEX_TEXTURE_IMAGE_UNITS);
  pi("MAX_COMBINED_TEXTURE_IMAGE_UNITS",GL_MAX_COMBINED_TEXTURE_IMAGE_UNITS);
  pi("MAX_TEXTURE_COORDS",GL_MAX_TEXTURE_COORDS);
  pi("MAX_VARYING_FLOATS",GL_MAX_VARYING_FLOATS);
  pi("MAX_VERTEX_ATTRIBS",GL_MAX_VERTEX_ATTRIBS);
  pi("MAX_VERTEX_UNIFORM_COMPONENTS",GL_MAX_VERTEX_UNIFORM_COMPONENTS);
  pi("MAX_FRAGMENT_UNIFORM_COMPONENTS",GL_MAX_FRAGMENT_UNIFORM_COMPONENTS);
  pi("MAX_DRAW_BUFFERS",GL_MAX_DRAW_BUFFERS);
  pi("MAX_COLOR_ATTACHMENTS_EXT",GL_MAX_COLOR_ATTACHMENTS_EXT);
  pi("MAX_TEXTURE_SIZE",GL_MAX_TEXTURE_SIZE);
  pi("MAX_RENDERBUFFER_SIZE_EXT",GL_MAX_RENDERBUFFER_SIZE_EXT);
  pi("MAX_SAMPLES_EXT",GL_MAX_SAMPLES_EXT);
  printf("EXTENSIONS:\n%s\n\n",glGetString(GL_EXTENSIONS));
  const char*V="#version 120\nvoid main(){gl_Position=ftransform();}\n";
  test("baseline vert 120",GL_VERTEX_SHADER,V);
  test("version 130",GL_FRAGMENT_SHADER,"#version 130\nout vec4 c;void main(){c=vec4(1);}\n");
  test("texture2DLod in frag (no ext)",GL_FRAGMENT_SHADER,"#version 120\nuniform sampler2D t;void main(){gl_FragColor=texture2DLod(t,vec2(0.5),0.0);}\n");
  test("texture2DLod in frag + ARB_shader_texture_lod",GL_FRAGMENT_SHADER,"#version 120\n#extension GL_ARB_shader_texture_lod : require\nuniform sampler2D t;void main(){gl_FragColor=texture2DLod(t,vec2(0.5),0.0);}\n");
  test("texture2DGradARB + ext",GL_FRAGMENT_SHADER,"#version 120\n#extension GL_ARB_shader_texture_lod : require\nuniform sampler2D t;void main(){gl_FragColor=texture2DGradARB(t,vec2(0.5),vec2(0.0),vec2(0.0));}\n");
  test("texture2DLod in vert",GL_VERTEX_SHADER,"#version 120\nuniform sampler2D t;void main(){gl_Position=ftransform()+texture2DLod(t,vec2(0.5),0.0);}\n");
  test("int->float implicit (1.20 allows)",GL_FRAGMENT_SHADER,"#version 120\nvoid main(){float f=1; gl_FragColor=vec4(f);}\n");
  test("vec3 x = 1 (scalar ctor implicit)",GL_FRAGMENT_SHADER,"#version 120\nvoid main(){vec3 v=1.0; gl_FragColor=vec4(v,1.0);}\n");
  test("array ctor vec2[](...) 1.20",GL_FRAGMENT_SHADER,"#version 120\nconst vec2 o[4]=vec2[4](vec2(0),vec2(1),vec2(2),vec2(3));void main(){gl_FragColor=vec4(o[2],0,1);}\n");
  test("vec2[4] name syntax",GL_FRAGMENT_SHADER,"#version 120\nvoid main(){vec2[4] o; o[0]=vec2(1); gl_FragColor=vec4(o[0],0,1);}\n");
  test("dynamic index uniform array in frag",GL_FRAGMENT_SHADER,"#version 120\nuniform vec2 o[8];uniform int k;void main(){vec2 s=vec2(0);for(int i=0;i<k;i++)s+=o[i];gl_FragColor=vec4(s,0,1);}\n");
  test("dynamic index local const array",GL_FRAGMENT_SHADER,"#version 120\nconst vec2 o[4]=vec2[4](vec2(0),vec2(1),vec2(2),vec2(3));uniform int k;void main(){gl_FragColor=vec4(o[k],0,1);}\n");
  test("bitwise ops (needs 130)",GL_FRAGMENT_SHADER,"#version 120\nuniform int k;void main(){int x=k&3;gl_FragColor=vec4(float(x));}\n");
  test("%% modulo int (needs 130)",GL_FRAGMENT_SHADER,"#version 120\nuniform int k;void main(){int x=k%3;gl_FragColor=vec4(float(x));}\n");
  test("EXT_gpu_shader4 bitwise",GL_FRAGMENT_SHADER,"#version 120\n#extension GL_EXT_gpu_shader4 : require\nuniform int k;void main(){int x=k&3;gl_FragColor=vec4(float(x));}\n");
  test("#extension after code",GL_FRAGMENT_SHADER,"#version 120\nuniform float a;\n#extension GL_ARB_shader_texture_lod : enable\nvoid main(){gl_FragColor=vec4(a);}\n");
  test("#if with trailing // comment",GL_FRAGMENT_SHADER,"#version 120\n#define A 1\n#if A == 1 // c\n#endif\nvoid main(){gl_FragColor=vec4(1);}\n");
  test("precision qualifier highp",GL_FRAGMENT_SHADER,"#version 120\nhighp float x=1.0;void main(){gl_FragColor=vec4(x);}\n");
  test("gl_FragData[4]",GL_FRAGMENT_SHADER,"#version 120\nvoid main(){gl_FragData[0]=vec4(1);gl_FragData[4]=vec4(1);}\n");
  test("shadow2D sampler2DShadow",GL_FRAGMENT_SHADER,"#version 120\nuniform sampler2DShadow s;void main(){gl_FragColor=shadow2D(s,vec3(0.5));}\n");
  test("non-const loop bound",GL_FRAGMENT_SHADER,"#version 120\nuniform int n;void main(){float s=0.0;for(int i=0;i<n;i++)s+=0.1;gl_FragColor=vec4(s);}\n");
  test("while/break",GL_FRAGMENT_SHADER,"#version 120\nuniform float n;void main(){float s=0.0;while(true){s+=0.1;if(s>n)break;}gl_FragColor=vec4(s);}\n");
  test("unused undeclared fn proto",GL_FRAGMENT_SHADER,"#version 120\nfloat f(float);void main(){gl_FragColor=vec4(1);}\n");
  test("uint type",GL_FRAGMENT_SHADER,"#version 120\nvoid main(){uint x=1u;gl_FragColor=vec4(1);}\n");
  test("float literal 1.0f suffix",GL_FRAGMENT_SHADER,"#version 120\nvoid main(){float x=1.0f;gl_FragColor=vec4(x);}\n");
  test("ternary mixed int/float",GL_FRAGMENT_SHADER,"#version 120\nuniform bool b;void main(){float x=b?1:0.5;gl_FragColor=vec4(x);}\n");
  test("mat3(mat4)",GL_FRAGMENT_SHADER,"#version 120\nuniform mat4 m;void main(){mat3 n=mat3(m);gl_FragColor=vec4(n[0],1);}\n");
  test("transpose/outerProduct 1.20",GL_FRAGMENT_SHADER,"#version 120\nuniform mat3 m;void main(){gl_FragColor=vec4(transpose(m)[0],1);}\n");
  test("inverse() (1.40)",GL_FRAGMENT_SHADER,"#version 120\nuniform mat3 m;void main(){gl_FragColor=vec4(inverse(m)[0],1);}\n");
  test("round()/trunc() (1.30)",GL_FRAGMENT_SHADER,"#version 120\nuniform float a;void main(){gl_FragColor=vec4(round(a));}\n");
  test("dFdx/fwidth",GL_FRAGMENT_SHADER,"#version 120\nvarying vec2 u;void main(){gl_FragColor=vec4(fwidth(u),dFdx(u.x),1);}\n");
  test("ARB_gpu_shader5",GL_FRAGMENT_SHADER,"#version 120\n#extension GL_ARB_gpu_shader5 : require\nvoid main(){gl_FragColor=vec4(1);}\n");
  test("EXT_geometry_shader4",GL_FRAGMENT_SHADER,"#version 120\n#extension GL_EXT_geometry_shader4 : require\nvoid main(){gl_FragColor=vec4(1);}\n");
  return 0;
}
