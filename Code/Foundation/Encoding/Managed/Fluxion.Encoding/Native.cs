// SPDX-License-Identifier: MIT OR Apache-2.0
using System.Runtime.InteropServices;
using System.Runtime.CompilerServices;
namespace Fluxion.Encoding;
internal static unsafe partial class Native {
    [StructLayout(LayoutKind.Sequential)] internal struct fx_encoding_base64_encode_options {
        internal uint url_safe;
        internal uint padding;
        internal nuint line_length;
        internal byte* line_ending;
        internal nuint line_ending_length;
    }
    [StructLayout(LayoutKind.Sequential)] internal struct fx_encoding_base64_decode_options {
        internal uint url_safe;
        internal uint padding;
        internal uint ignore_whitespace;
        internal uint canonical;
    }
    [StructLayout(LayoutKind.Sequential)] internal struct fx_encoding_hex_encode_options {
        internal uint upper;
        internal byte* separator;
        internal nuint separator_length;
    }
    [StructLayout(LayoutKind.Sequential)] internal struct fx_encoding_hex_decode_options {
        internal uint ignore_whitespace;
        internal byte* separators;
        internal nuint separators_length;
    }
    [StructLayout(LayoutKind.Sequential)] internal struct fx_encoding_dump_options {
        internal nuint columns;
        internal nuint base_offset;
        internal uint show_offset;
        internal uint show_ascii;
        internal uint upper;
    }
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial uint fx_encoding_abi_version();
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_base64_encoded_len(nuint @length, fx_encoding_base64_encode_options* @options, nuint* @result);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_base64_decoded_len(byte* @text, nuint @length, fx_encoding_base64_decode_options* @options, nuint* @result);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_base64_encode(byte* @out, nuint @capacity, byte* @bytes, nuint @length, fx_encoding_base64_encode_options* @options, nuint* @written);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_base64_decode(byte* @out, nuint @capacity, byte* @text, nuint @length, fx_encoding_base64_decode_options* @options, nuint* @written);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_base64_encode_writer(nint @write, void* @context, byte* @bytes, nuint @length, fx_encoding_base64_encode_options* @options);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_hex_encoded_len(nuint @length, fx_encoding_hex_encode_options* @options, nuint* @result);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_hex_decoded_len(byte* @text, nuint @length, fx_encoding_hex_decode_options* @options, nuint* @result);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_hex_encode(byte* @out, nuint @capacity, byte* @bytes, nuint @length, fx_encoding_hex_encode_options* @options, nuint* @written);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_hex_decode(byte* @out, nuint @capacity, byte* @text, nuint @length, fx_encoding_hex_decode_options* @options, nuint* @written);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_hex_encode_writer(nint @write, void* @context, byte* @bytes, nuint @length, fx_encoding_hex_encode_options* @options);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_hex_digit_value(byte @character);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial byte fx_encoding_hex_digit_char(uint @value, uint @upper);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_hex_dump(byte* @out, nuint @capacity, byte* @bytes, nuint @length, fx_encoding_dump_options* @options, nuint* @written);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_hex_dump_len(nuint @length, fx_encoding_dump_options* @options, nuint* @result);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_hex_dump_writer(nint @write, void* @context, byte* @bytes, nuint @length, fx_encoding_dump_options* @options);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_endian_read(byte* @raw, nuint @width, byte* @bytes, nuint @length, nuint @offset, uint @order);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_endian_write(byte* @out, nuint @capacity, nuint @offset, byte* @raw, nuint @width, uint @order);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_endian_swap(byte* @bytes, nuint @width);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_varint_encode(byte* @out, nuint @capacity, byte* @raw, uint @bits, uint @is_signed, nuint* @written);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_varint_decode(byte* @raw, uint @bits, uint @is_signed, byte* @bytes, nuint @length, nuint* @consumed);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_varint_encoded_len(byte* @raw, uint @bits, uint @is_signed, nuint* @result);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_varint_len(byte* @bytes, nuint @length, nuint* @result);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial ulong fx_encoding_zigzag(ulong @raw, uint @bits);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial ulong fx_encoding_unzigzag(ulong @value, uint @bits);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_bits_write(byte* @out, nuint @capacity, nuint* @cursor, ulong @value, uint @count);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_bits_read(byte* @bytes, nuint @length, nuint* @cursor, uint @count, ulong* @value);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_bits_zeroes(byte* @out, nuint @capacity, nuint* @cursor, nuint @count);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial uint fx_encoding_bits_needed(ulong @maximum);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_range_encode(float @minimum, float @maximum, uint @bits, float @value, uint* @result);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_range_decode(float @minimum, float @maximum, uint @bits, uint @value, float* @result);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_range_step(float @minimum, float @maximum, uint @bits, float* @result);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_angle_encode(uint @bits, float @radians, uint* @result);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_angle_decode(uint @bits, uint @value, float* @result);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_normal_encode(uint @bits, float* @vector, uint* @result);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_normal_decode(uint @bits, uint* @value, float* @result);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_rotation_encode(uint @bits, float* @quaternion, uint* @result);
    [LibraryImport("fluxion_encoding")]
    [UnmanagedCallConv(CallConvs = [typeof(CallConvCdecl)])]
    internal static partial int fx_encoding_rotation_decode(uint @bits, uint* @value, float* @result);
    static Native() { if (fx_encoding_abi_version() != 1) throw new BadImageFormatException("Fluxion Encoding ABI mismatch"); }
}
