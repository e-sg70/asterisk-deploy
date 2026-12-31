#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Edit one asterisk config file

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'cfg_title'}, "", undef, 1, 1);
&acl_can('configs') || &error($text{'eacl'});

my $file = $in{'file'};
my @configs = &list_ast_configs();
my ($found) = grep { $_->[0] eq $file } @configs;
&error(&text('cfg_efile', &html_escape($file))) if (!$found);
&error(&text('logs_efile', &html_escape($file))) if (!-r $file);

if ($in{'saved'}) {
	print &ui_alert($text{'cfg_saved'}, 'success');
	}

my $content = &read_file_contents($file);
my @inc = &config_included_by($file);
if (@inc) {
	print &ui_alert(&text('cfg_included', join(", ", @inc)), 'info');
	}

print &ui_form_start("save_config.cgi", "post");
print &ui_hidden("file", $file);
print &ui_table_start(&html_escape($found->[1])." &nbsp; ".
		      &html_escape($file));
print &ui_table_row(undef,
	&ui_textarea("content", $content, 110, 30));
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'save'} ] ]);

print &ui_link("view_config.cgi?file=".&urlize($file)."&download=1",
	       $text{'logs_download'});
print "<p>\n";

&ui_print_footer("list_configs.cgi", $text{'cfg_return'});
