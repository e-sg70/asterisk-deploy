#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Cleanup recordings older than N days

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('recordings') || &error($text{'eacl'});

&error(&text('index_invalid', $text{'rec_retention'}))
	if ($in{'days'} eq '' || !&valid_int($in{'days'}, 1, 3650));
&error($text{'rec_needconfirm'}) if ($in{'confirm'} ne 'confirm');

my ($n, $freed) = &recordings_cleanup($in{'days'});
&redirect("recordings.cgi?cleaned=".&urlize($n)."&freed=".&urlize($freed));
