#include <shaderc/shaderc.h>

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cctype>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

namespace
{
    constexpr uint8_t kShaderBinVersion = 14;
    constexpr uint8_t kUniformFragmentBit = 0x10;

    struct UniformField
    {
        std::string name;
        uint8_t type;
        uint16_t num;
        uint16_t regIndex;
        uint16_t regCount;
    };

    struct ShaderMeta
    {
        std::vector<UniformField> uniforms;
        std::vector<uint16_t> attrs;
        uint16_t size = 0;
    };

    uint32_t makeFourCC(char a, char b, char c, uint8_t d)
    {
        return uint32_t(uint8_t(a))
             | (uint32_t(uint8_t(b)) << 8)
             | (uint32_t(uint8_t(c)) << 16)
             | (uint32_t(d) << 24);
    }

    void writeU8(std::vector<uint8_t>& out, uint8_t v)
    {
        out.push_back(v);
    }

    void writeU16(std::vector<uint8_t>& out, uint16_t v)
    {
        out.push_back(uint8_t(v));
        out.push_back(uint8_t(v >> 8));
    }

    void writeU32(std::vector<uint8_t>& out, uint32_t v)
    {
        out.push_back(uint8_t(v));
        out.push_back(uint8_t(v >> 8));
        out.push_back(uint8_t(v >> 16));
        out.push_back(uint8_t(v >> 24));
    }

    bool readFile(const char* path, std::string& out)
    {
        std::ifstream f(path, std::ios::binary);
        if (!f) return false;
        out.assign(std::istreambuf_iterator<char>(f), std::istreambuf_iterator<char>());
        return true;
    }

    bool writeFile(const char* path, const std::vector<uint8_t>& data)
    {
        std::ofstream f(path, std::ios::binary);
        if (!f) return false;
        f.write(reinterpret_cast<const char*>(data.data()), std::streamsize(data.size()));
        return bool(f);
    }

    std::string trim(const std::string& s)
    {
        size_t begin = 0;
        while (begin < s.size() && std::isspace(static_cast<unsigned char>(s[begin]))) ++begin;
        size_t end = s.size();
        while (end > begin && std::isspace(static_cast<unsigned char>(s[end - 1]))) --end;
        return s.substr(begin, end - begin);
    }

    uint16_t alignUp(uint16_t value, uint16_t alignment)
    {
        return uint16_t((value + alignment - 1) / alignment * alignment);
    }

    int attribId(const std::string& name)
    {
        static const char* const kAttribs[] = {
            "a_position", "a_normal", "a_tangent", "a_bitangent",
            "a_color0", "a_color1", "a_color2", "a_color3",
            "a_indices", "a_weight",
            "a_texcoord0", "a_texcoord1", "a_texcoord2", "a_texcoord3",
            "a_texcoord4", "a_texcoord5", "a_texcoord6", "a_texcoord7",
            "a_texcoord8", "a_texcoord9", "a_texcoord10", "a_texcoord11",
            "a_texcoord12", "a_texcoord13", "a_texcoord14", "a_texcoord15",
        };
        for (int i = 0; i < int(sizeof(kAttribs) / sizeof(kAttribs[0])); ++i)
        {
            if (name == kAttribs[i]) return i;
        }
        return -1;
    }

    bool parseShaderMeta(const std::string& source, bool vertex, ShaderMeta& meta)
    {
        size_t pos = 0;
        while ((pos = source.find("uniform", pos)) != std::string::npos)
        {
            const size_t brace = source.find('{', pos);
            if (brace == std::string::npos) break;
            const size_t semicolon = source.find(';', pos);
            if (semicolon != std::string::npos && semicolon < brace)
            {
                pos = semicolon + 1;
                continue;
            }
            const size_t close = source.find('}', brace);
            if (close == std::string::npos)
            {
                std::fprintf(stderr, "unterminated uniform block\n");
                return false;
            }

            std::string block = source.substr(brace + 1, close - brace - 1);
            size_t fieldStart = 0;
            while (fieldStart < block.size())
            {
                size_t fieldEnd = block.find(';', fieldStart);
                if (fieldEnd == std::string::npos) fieldEnd = block.size();
                std::string field = trim(block.substr(fieldStart, fieldEnd - fieldStart));
                fieldStart = fieldEnd + 1;
                if (field.empty()) continue;

                std::istringstream in(field);
                std::string typeName;
                std::string name;
                in >> typeName >> name;
                if (typeName.empty() || name.empty())
                {
                    std::fprintf(stderr, "unsupported uniform field: %s\n", field.c_str());
                    return false;
                }
                uint16_t arrayLen = 1;
                const size_t bracket = name.find('[');
                if (bracket != std::string::npos)
                {
                    const size_t closeBracket = name.find(']', bracket);
                    if (closeBracket != std::string::npos)
                        arrayLen = uint16_t(std::atoi(name.c_str() + bracket + 1));
                    name.resize(bracket);
                }
                if (arrayLen == 0) arrayLen = 1;

                uint8_t type = 0;
                uint16_t regCount = 0;
                if (typeName == "mat4")
                {
                    type = 4;
                    regCount = uint16_t(4 * arrayLen);
                }
                else if (typeName == "vec4")
                {
                    type = 2;
                    regCount = arrayLen;
                }
                else
                {
                    std::fprintf(stderr, "unsupported uniform type: %s\n", typeName.c_str());
                    return false;
                }

                // bgfx uniform metadata: regIndex is the BYTE offset inside
                // the shader's constant buffer; regCount is the float4
                // (16-byte) count the uniform occupies (mat4 = 4,
                // vec4[N] = N).
                const uint16_t regIndex = alignUp(meta.size, 16);
                meta.uniforms.push_back(UniformField{
                    .name = name,
                    .type = type,
                    .num = arrayLen,
                    .regIndex = regIndex,
                    .regCount = regCount,
                });
                meta.size = uint16_t(regIndex + regCount * 16);
            }
            pos = close + 1;
        }

        if (vertex)
        {
            std::istringstream lines(source);
            std::string line;
            while (std::getline(lines, line))
            {
                if (line.find("layout") == std::string::npos) continue;
                if (line.find(" in ") == std::string::npos) continue;
                const size_t semicolon = line.find(';');
                if (semicolon == std::string::npos) continue;
                std::string decl = trim(line.substr(0, semicolon));
                const size_t start = decl.find_last_of(" \t");
                if (start == std::string::npos) continue;
                std::string name = trim(decl.substr(start + 1));
                const int id = attribId(name);
                if (id < 0)
                {
                    std::fprintf(stderr, "unknown vertex attribute: %s\n", name.c_str());
                    return false;
                }
                meta.attrs.push_back(uint16_t(id));
            }
        }

        return true;
    }
}

int main(int argc, char** argv)
{
    if (argc != 4)
    {
        std::fprintf(stderr, "usage: %s <input.glsl> <output.sc> <vertex|fragment|compute>\n", argv[0]);
        return 2;
    }

    const char* inputPath = argv[1];
    const char* outputPath = argv[2];
    const char* stageName = argv[3];

    shaderc_shader_kind kind;
    char stageChar;
    if (0 == std::strcmp(stageName, "vertex"))
    {
        kind = shaderc_vertex_shader;
        stageChar = 'V';
    }
    else if (0 == std::strcmp(stageName, "fragment"))
    {
        kind = shaderc_fragment_shader;
        stageChar = 'F';
    }
    else if (0 == std::strcmp(stageName, "compute"))
    {
        kind = shaderc_compute_shader;
        stageChar = 'C';
    }
    else
    {
        std::fprintf(stderr, "unknown stage: %s\n", stageName);
        return 2;
    }

    std::string source;
    if (!readFile(inputPath, source))
    {
        std::fprintf(stderr, "failed to read %s\n", inputPath);
        return 1;
    }

    ShaderMeta meta;
    if (!parseShaderMeta(source, kind == shaderc_vertex_shader, meta))
    {
        std::fprintf(stderr, "failed to parse shader metadata: %s\n", inputPath);
        return 1;
    }

    shaderc_compiler_t compiler = shaderc_compiler_initialize();
    shaderc_compile_options_t options = shaderc_compile_options_initialize();
    shaderc_compilation_result_t result = shaderc_compile_into_spv(
        compiler, source.data(), source.size(), kind, inputPath, "main", options);

    const shaderc_compilation_status status = shaderc_result_get_compilation_status(result);
    if (status != shaderc_compilation_status_success)
    {
        std::fprintf(stderr, "shaderc failed: %s\n", shaderc_result_get_error_message(result));
        shaderc_result_release(result);
        shaderc_compile_options_release(options);
        shaderc_compiler_release(compiler);
        return 1;
    }

    const char* spirv = shaderc_result_get_bytes(result);
    const size_t spirvSize = shaderc_result_get_length(result);

    std::vector<uint8_t> cso;
    cso.reserve(32 + spirvSize);

    writeU32(cso, makeFourCC(stageChar, 'S', 'H', kShaderBinVersion));
    writeU32(cso, 0);
    writeU32(cso, 0);
    writeU32(cso, 0);
    writeU32(cso, 0);
    writeU16(cso, uint16_t(meta.uniforms.size()));
    for (const UniformField& field : meta.uniforms)
    {
        writeU8(cso, uint8_t(field.name.size()));
        cso.insert(cso.end(), field.name.begin(), field.name.end());
        const uint8_t typeByte = uint8_t(field.type
            | (kind == shaderc_fragment_shader ? kUniformFragmentBit : 0));
        writeU8(cso, typeByte);
        // The packaged bgfx build reads uniform `num` as u8 for every shader
        // bin version (no u16 readUniformNum path), so emit a single byte or
        // every record after the first misaligns and Shader::create crashes.
        writeU8(cso, uint8_t(field.num));
        writeU16(cso, field.regIndex);
        writeU16(cso, field.regCount);
        writeU8(cso, 0);
        writeU8(cso, 0);
        writeU16(cso, 0);
    }
    writeU32(cso, uint32_t(spirvSize));
    cso.insert(cso.end(), spirv, spirv + spirvSize);
    writeU8(cso, 0);
    writeU8(cso, uint8_t(meta.attrs.size()));
    for (uint16_t attr : meta.attrs) writeU16(cso, attr);
    writeU16(cso, meta.size);

    shaderc_result_release(result);
    shaderc_compile_options_release(options);
    shaderc_compiler_release(compiler);

    if (!writeFile(outputPath, cso))
    {
        std::fprintf(stderr, "failed to write %s\n", outputPath);
        return 1;
    }

    std::printf("cooked %s -> %s (%zu bytes)\n", inputPath, outputPath, cso.size());
    return 0;
}
