#include <shaderc/shaderc.h>

#include <cstdint>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <string>
#include <vector>

namespace
{
    constexpr uint8_t kShaderBinVersion = 14;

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
    writeU16(cso, 0);
    writeU32(cso, uint32_t(spirvSize));
    cso.insert(cso.end(), spirv, spirv + spirvSize);
    writeU8(cso, 0);
    writeU8(cso, 0);
    writeU16(cso, 0);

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
