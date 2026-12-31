#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Delete an IVR

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('ivr') || &error($text{'eacl'});

my $name = $in{'name'};
&error($text{'ivr_ename'}) if (!&valid_id($name));
&error(&text('ivr_enoexists', &html_escape($name)))
	if (!defined(&get_ivr($name)));
&error($text{'rec_needconfirm'}) if ($in{'confirm'} ne 'confirm');
&delete_ivr($name);
&redirect("ivr.cgi?deleted=".&urlize($name));
