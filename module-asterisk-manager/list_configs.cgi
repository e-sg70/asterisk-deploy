#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Config files list

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'cfg_title'}, "", undef, 1, 1);
&acl_can('configs') || &error($text{'eacl'});

my @configs = &list_ast_configs();

print &text('cfg_count', scalar(@configs)),"<p>\n";

if (!@configs) {
	print &ui_alert(&text('cfg_none'), 'warning');
	}
else {
	print &ui_columns_start([ $text{'cfg_name'}, $text{'cfg_path'},
				  $text{'cfg_size'}, "" ]);
	foreach my $cf (@configs) {
		my $size = -s $cf->[0];
		print &ui_columns_row([
			&ui_link("edit_config.cgi?file=".&urlize($cf->[0]),
				 $cf->[1]),
			$cf->[0],
			&nice_size($size),
			&ui_link("edit_config.cgi?file=".&urlize($cf->[0]),
				 $text{'edit'}),
			]);
		}
	print &ui_columns_end();
	}

&ui_print_footer("index.cgi", $text{'index_return'});
