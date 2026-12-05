#!/usr/bin/perl
# tga_normalize.pl IN OUT
# Rewrites a TGA (type 2 or 10, 24 or 32 bpp, any vertical origin) as the
# most conservative form the 3.3.5a client loads: type 2 (uncompressed),
# 32 bpp BGRA, 8 alpha bits, bottom-left origin.
use strict; use warnings;
my ($in, $out) = @ARGV;
open my $fh, '<:raw', $in or die "open $in: $!";
local $/; my $d = <$fh>; close $fh;
my @h = unpack('C18', substr($d, 0, 18));
my ($idlen, $cmtype, $type) = @h[0, 1, 2];
my $w = $h[12] + 256 * $h[13];
my $hgt = $h[14] + 256 * $h[15];
my $bpp = $h[16];
my $desc = $h[17];
die "$in: colour-mapped TGA not supported\n" if $cmtype;
die "$in: unsupported type $type\n" unless $type == 2 || $type == 10;
die "$in: unsupported bpp $bpp\n" unless $bpp == 24 || $bpp == 32;
my $bp = $bpp / 8;
my $pos = 18 + $idlen;
my $n = $w * $hgt;
my $px = '';
if ($type == 2) {
    $px = substr($d, $pos, $n * $bp);
} else {
    my $got = 0;
    while ($got < $n) {
        my $c = ord(substr($d, $pos++, 1));
        my $cnt = ($c & 0x7f) + 1;
        if ($c & 0x80) { $px .= substr($d, $pos, $bp) x $cnt; $pos += $bp; }
        else { $px .= substr($d, $pos, $cnt * $bp); $pos += $cnt * $bp; }
        $got += $cnt;
    }
}
if ($bp == 3) {  # add opaque alpha
    my $o = '';
    for (my $i = 0; $i < length($px); $i += 3) { $o .= substr($px, $i, 3) . "\xff"; }
    $px = $o;
}
my $row = $w * 4;
if ($desc & 0x20) {  # top-left origin -> flip to bottom-left
    my $o = '';
    for (my $y = $hgt - 1; $y >= 0; $y--) { $o .= substr($px, $y * $row, $row); }
    $px = $o;
}
my $hdr = pack('C3 v2 C v4 C2', 0, 0, 2, 0, 0, 0, 0, 0, $w, $hgt, 32, 0x08);
open my $oh, '>:raw', $out or die "write $out: $!";
print $oh $hdr, $px;
close $oh;
