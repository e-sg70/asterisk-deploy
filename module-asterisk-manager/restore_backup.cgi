#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Restore a backup (with confirmation) and reload asterisk

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('backup') || &error($text{'eacl'});
&error($text{'bkp_needconfirm'}) if ($in{'confirm'} ne '1');

&backup_restore($in{'file'});
&reload_asterisk();
&redirect("backup.cgi?restored=1");
