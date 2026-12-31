#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Dialplan contexts table

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'dp_title'}, "", undef, 1, 1);
&acl_can('dialplan') || &error($text{'eacl'});

my $file = $config{'extensions_file'};
print &ui_subheading(&html_escape($file));

if ($in{'deleted'}) {
	print &ui_alert(&text('ctx_deleted', &html_escape($in{'deleted'})),
			'success');
	}
if ($in{'saved'}) {
	print &ui_alert(&text('ctx_saved', &html_escape($in{'saved'})),
			'success');
	}

if (!-r $file) {
	print &ui_alert(&text('logs_efile', &html_escape($file)), 'warning');
	&ui_print_footer("index.cgi", $text{'index_return'});
	return;
	}

my @ctxs = &list_contexts_struct($file);
print &text('ctx_count', scalar(@ctxs)),"<p>\n";

print &ui_buttons_start();
print &ui_buttons_row("edit_context.cgi", $text{'ctx_add'}, "");
print &ui_buttons_end();

if (!@ctxs) {
	print "<p>",$text{'ctx_none'},"<p>\n";
	}
else {
	print &ui_columns_start([ $text{'ctx_name'}, $text{'ctx_extens'},
				  $text{'ctx_lines'}, "", "" ]);
	foreach my $ctx (@ctxs) {
		print &ui_columns_row([
			&ui_link("edit_context.cgi?name=".&urlize($ctx->{'name'}).
				 "&file=".&urlize($file), $ctx->{'name'}),
			$ctx->{'extens'},
			$ctx->{'end'} - $ctx->{'start'},
			&ui_link("edit_context.cgi?name=".&urlize($ctx->{'name'}).
				 "&file=".&urlize($file), $text{'edit'}),
			&ui_link("delete_context.cgi?name=".&urlize($ctx->{'name'}).
				 "&file=".&urlize($file), $text{'del'}),
			]);
		}
	print &ui_columns_end();
	}

print &ui_hr();
print &ui_link("edit_config.cgi?file=".&urlize($file),
	       $text{'dp_rawedit'});
print "<p>\n";

&ui_print_footer("index.cgi", $text{'index_return'});
