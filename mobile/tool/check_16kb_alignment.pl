#!/usr/bin/env perl
# Checks that every 64-bit native library in an APK or AAB is 16 KB-aligned (ADR-0014, ADR-0026):
# each PT_LOAD segment's p_align must be at least 16384. Devices with 16 KB pages are 64-bit only, so
# arm64-v8a and x86_64 are checked and armeabi-v7a is not. Google Play requires this for apps that
# target Android 15 and later.
#
# The ELF program headers are read here, so the check needs only perl and unzip (no readelf, no
# Android SDK). The APK's zip alignment of stored libraries is checked separately with zipalign.
#
# Usage: tool/check_16kb_alignment.pl <app.apk|app.aab>
# Exit code 0 = aligned, 1 = a library isn't, 2 = usage error.
use strict;
use warnings;

my $min_align = 16384;
my $archive = shift @ARGV or do { print STDERR "Usage: $0 <app.apk|app.aab>\n"; exit 2 };
-f $archive or do { print STDERR "error: '$archive' not found\n"; exit 2 };

open my $list, '-|', 'unzip', '-Z1', $archive or die "error: unzip failed: $!\n";
my @libs = grep { m{\A(?:[^/]+/)?lib/(?:arm64-v8a|x86_64)/[^/]+\.so\z} } map { chomp; $_ } <$list>;
close $list;

my $problems = 0;
for my $lib (@libs) {
    my $bytes = do {
        open my $fh, '-|', 'unzip', '-p', $archive, $lib or die "error: unzip -p failed: $!\n";
        binmode $fh;
        local $/;
        <$fh>;
    };
    $bytes = '' unless defined $bytes;

    if (length($bytes) < 64 || substr($bytes, 0, 4) ne "\x7fELF") {
        print "FAIL: $lib is not an ELF file\n";
        $problems++;
        next;
    }
    my ($class, $data) = unpack('x4 C C', $bytes);
    if ($class != 2 || $data != 1) {
        print "FAIL: $lib is not a 64-bit little-endian ELF file\n";
        $problems++;
        next;
    }

    my $phoff = unpack('Q<', substr($bytes, 0x20, 8));
    my $phentsize = unpack('v', substr($bytes, 0x36, 2));
    my $phnum = unpack('v', substr($bytes, 0x38, 2));
    my $loads = 0;
    for my $i (0 .. $phnum - 1) {
        my $offset = $phoff + $i * $phentsize;
        last if $offset + 0x38 > length $bytes;
        my $type = unpack('V', substr($bytes, $offset, 4));
        next unless $type == 1;    # PT_LOAD
        $loads++;
        my $align = unpack('Q<', substr($bytes, $offset + 0x30, 8));
        if ($align < $min_align) {
            printf "FAIL: %s has a LOAD segment aligned to %d bytes (needs %d)\n", $lib, $align, $min_align;
            $problems++;
        }
    }
    if ($loads == 0) {
        print "FAIL: $lib has no LOAD segment\n";
        $problems++;
    }
}

if (@libs == 0) {
    print "FAIL: no arm64-v8a or x86_64 libraries in $archive\n";
    exit 1;
}
if ($problems > 0) {
    print STDERR "check_16kb_alignment: $problems problem(s)\n";
    exit 1;
}
printf "check_16kb_alignment: OK: %d 64-bit librar%s aligned to 16 KB or more\n",
    scalar @libs, @libs == 1 ? 'y' : 'ies';
