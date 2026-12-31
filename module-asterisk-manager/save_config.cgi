#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Save an edited asterisk config file, with reload

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('configs') || &error($text{'eacl'});

my $file = $in{'file'};
my @configs = &list_ast_configs();
my ($found) = grep { $_->[0] eq $file } @configs;
&error(&text('cfg_efile', &html_escape($file))) if (!$found);
&error(&text('logs_efile', &html_escape($file))) if (!-r $file);

&lock_file($file);
&open_tempfile(my $FILE, ">$file");
&print_tempfile($FILE, $in{'content'});
&close_tempfile($FILE);
&unlock_file($file);
&webmin_log('modify', 'config', $file, { });

&reload_asterisk() if ($in{'reload'});
&redirect("edit_config.cgi?file=".&urlize($file).
	  ($in{'reload'} ? '&saved=1' : '&saved=1'));
