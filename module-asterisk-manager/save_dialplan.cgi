#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Save and optionally reload the dialplan

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
no warnings 'closure';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('dialplan') || &error($text{'eacl'});

my $file = $config{'extensions_file'};
&error(&text('logs_efile', $file)) if (!-r $file);

&lock_file($file);
my $FILE;
&open_tempfile($FILE, ">$file");
&print_tempfile($FILE, $in{'content'});
&close_tempfile($FILE);
&unlock_file($file);
&webmin_log('modify', 'dialplan', $file, { });

if ($in{'reload'}) {
	&run_cli('dialplan reload');
	&redirect("dialplan.cgi?reloaded=1");
	}
&redirect("dialplan.cgi?saved=1");
