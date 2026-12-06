#!/usr/bin/env perl
# Fails if a source file contains raw invisible or bidirectional control characters. They must be
# written as escapes instead. Raw bidi controls can make code read differently from how it compiles
# ("Trojan Source", CVE-2021-42574), and invisible characters hide bugs in string literals.
#
# Checked: U+00A0, U+00AD, U+200B-U+200F, U+202A-U+202E, U+2066-U+2069, U+FEFF. A U+FEFF byte-order
# mark as the very first character of a file is allowed. Files that aren't valid UTF-8 fail too.
#
# Usage: .github/scripts/check_invisible_chars.pl [file...]
#   With no arguments, checks every .dart .cs .kt .kts .xml .sh .ps1 .yml file in the repo that is
#   tracked, or untracked and not ignored (so a new file fails before it's added).
#   Data files (contracts JSON, ARB files) aren't checked: they may hold these characters on purpose,
#   written as \u escapes.
# Exit code 0 = clean, 1 = problems found.
use strict;
use warnings;
use Encode qw(decode FB_CROAK);

my $extensions = qr/\.(?:dart|cs|kt|kts|xml|sh|ps1|yml)\z/;

my %names = (
    0x00A0 => 'NO-BREAK SPACE',
    0x00AD => 'SOFT HYPHEN',
    0x200B => 'ZERO WIDTH SPACE',
    0x200C => 'ZERO WIDTH NON-JOINER',
    0x200D => 'ZERO WIDTH JOINER',
    0x200E => 'LEFT-TO-RIGHT MARK',
    0x200F => 'RIGHT-TO-LEFT MARK',
    0x202A => 'LEFT-TO-RIGHT EMBEDDING',
    0x202B => 'RIGHT-TO-LEFT EMBEDDING',
    0x202C => 'POP DIRECTIONAL FORMATTING',
    0x202D => 'LEFT-TO-RIGHT OVERRIDE',
    0x202E => 'RIGHT-TO-LEFT OVERRIDE',
    0x2066 => 'LEFT-TO-RIGHT ISOLATE',
    0x2067 => 'RIGHT-TO-LEFT ISOLATE',
    0x2068 => 'FIRST STRONG ISOLATE',
    0x2069 => 'POP DIRECTIONAL ISOLATE',
    0xFEFF => 'ZERO WIDTH NO-BREAK SPACE (BOM not at the start)',
);

my $forbidden = qr/[\x{00A0}\x{00AD}\x{200B}-\x{200F}\x{202A}-\x{202E}\x{2066}-\x{2069}\x{FEFF}]/;

my @files;
if (@ARGV) {
    @files = @ARGV;
} else {
    my $root = `git rev-parse --show-toplevel`;
    die "error: not inside a git repository\n" if $? != 0;
    chomp $root;
    chdir $root or die "error: can't enter $root: $!\n";
    local $/ = "\0";
    # Tracked files, and untracked ones that aren't ignored, so a new file is checked before it's added.
    open my $git, '-|', 'git', 'ls-files', '-z', '--cached', '--others', '--exclude-standard'
        or die "error: git ls-files failed: $!\n";
    while (my $path = <$git>) {
        chomp $path;
        push @files, $path if $path =~ $extensions && -f $path;
    }
    close $git;
}

my $problems = 0;
for my $file (@files) {
    my $bytes = do {
        open my $fh, '<:raw', $file or do { print "$file: can't read: $!\n"; $problems++; next };
        local $/;
        <$fh>;
    };
    $bytes = '' unless defined $bytes;

    my $text = eval { decode('UTF-8', $bytes, FB_CROAK) };
    if (!defined $text) {
        print "$file: not valid UTF-8\n";
        $problems++;
        next;
    }

    # A byte-order mark as the very first character is allowed.
    $text =~ s/\A\x{FEFF}//;

    my $line_number = 0;
    for my $line (split /\n/, $text, -1) {
        $line_number++;
        while ($line =~ /($forbidden)/g) {
            my $code = ord $1;
            printf "%s:%d:%d: raw U+%04X %s; write it as an escape\n",
                $file, $line_number, pos($line), $code, $names{$code};
            $problems++;
        }
    }
}

if ($problems > 0) {
    print STDERR "check_invisible_chars: $problems problem(s)\n";
    exit 1;
}
printf "check_invisible_chars: OK (%d file%s)\n", scalar @files, @files == 1 ? '' : 's';
